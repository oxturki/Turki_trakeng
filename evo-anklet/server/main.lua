local QBCore = exports['qb-core']:GetCoreObject()
local ActiveAnklets = {}

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. Helper & Database Initialization
-- ─────────────────────────────────────────────────────────────────────────────

-- دالة للتحقق من صلاحية الوظيفة والرتبة
local function IsAuthorized(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return false end
    local job = Player.PlayerData.job
    return Config.AllowedJobs[job.name] and job.grade.level >= Config.AllowedJobs[job.name]
end

-- استرجاع الأساور النشطة والبيانات من قاعدة البيانات عند تشغيل السكربت
MySQL.ready(function()
    -- إنشاء أو تعديل جدول الأساور ليشمل الأعمدة الجديدة
    MySQL.Async.execute([[
        CREATE TABLE IF NOT EXISTS `evo_anklets` (
            `citizenid` VARCHAR(50) NOT NULL,
            `firstname` VARCHAR(50) DEFAULT NULL,
            `lastname` VARCHAR(50) DEFAULT NULL,
            `allowed_zones` LONGTEXT DEFAULT NULL,
            `description` TEXT DEFAULT NULL,
            `incident_id` VARCHAR(50) DEFAULT NULL,
            `end_date` VARCHAR(20) DEFAULT NULL,
            `date` VARCHAR(20) DEFAULT NULL,
            PRIMARY KEY (`citizenid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])

    local results = MySQL.Sync.fetchAll('SELECT * FROM evo_anklets', {})
    for _, row in ipairs(results) do
        local allowed = row.allowed_zones and json.decode(row.allowed_zones) or {}

        ActiveAnklets[row.citizenid] = {
            firstname = row.firstname,
            lastname = row.lastname,
            allowedZones = allowed,
            description = row.description or "",
            incidentId = row.incident_id or "",
            endDate = row.end_date or "",
            date = row.date,
            coords = nil
        }
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. Callbacks & Terminal Integration
-- ─────────────────────────────────────────────────────────────────────────────

-- جلب قائمة المتهمين الملبسين للسوار للوحة التحكم NUI
QBCore.Functions.CreateCallback('evo-anklet:server:GetAnkletList', function(source, cb)
    if not IsAuthorized(source) then return cb({}) end
    
    local list = {}
    for cid, data in pairs(ActiveAnklets) do
        local targetPlayer = QBCore.Functions.GetPlayerByCitizenId(cid)
        table.insert(list, {
            citizenid = cid,
            firstname = data.firstname,
            lastname = data.lastname,
            online = targetPlayer ~= nil,
            allowedZones = data.allowedZones or {},
            description = data.description or "",
            incidentId = data.incidentId or "",
            endDate = data.endDate or "",
            date = data.date,
            coords = data.coords or nil
        })
    end
    cb(list)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- 3. Live Tracking & Broadcast (Live Map)
-- ─────────────────────────────────────────────────────────────────────────────

-- استقبال الإحداثيات الحية من العميل الحامل للسوار ونشرها للشرطة
RegisterNetEvent('evo-anklet:server:UpdateLocation', function(coords)
    local src = source
    local TargetPlayer = QBCore.Functions.GetPlayer(src)
    if not TargetPlayer then return end

    local cid = TargetPlayer.PlayerData.citizenid

    if ActiveAnklets[cid] then
        ActiveAnklets[cid].coords = coords
        ActiveAnklets[cid].targetSrc = src

        -- إرسال الإحداثيات الحية لكل أفراد أجهزة الأمن المسموح لهم
        for jobName, _ in pairs(Config.AllowedJobs) do
            local policePlayers = QBCore.Functions.GetPlayersByJob(jobName)
            for _, policeSrc in ipairs(policePlayers) do
                TriggerClientEvent('evo-anklet:client:UpdateLiveMap', policeSrc, {
                    citizenid = cid,
                    firstname = ActiveAnklets[cid].firstname,
                    lastname = ActiveAnklets[cid].lastname,
                    coords = coords
                })
            end
        end
    end
end)

-- استقبال إنذار خرق المنطقة المحظورة
RegisterNetEvent('evo-anklet:server:ZoneBreachAlert', function(coords, reason)
    local src = source
    local TargetPlayer = QBCore.Functions.GetPlayer(src)
    if not TargetPlayer then return end

    local name = TargetPlayer.PlayerData.charinfo.firstname .. " " .. TargetPlayer.PlayerData.charinfo.lastname

    for jobName, _ in pairs(Config.AllowedJobs) do
        local policePlayers = QBCore.Functions.GetPlayersByJob(jobName)
        for _, policeSrc in ipairs(policePlayers) do
            local Officer = QBCore.Functions.GetPlayer(policeSrc)
            if Officer and Officer.PlayerData.job.grade.level >= (Config.AlertMinGrade or 0) then
                TriggerClientEvent('evo-anklet:client:PlayBreachAlert', policeSrc, name, coords, reason)
            end
        end
    end
end)

-- إعادة تفعيل السوار للاعب المتصل حديثاً إن كان مسجلاً في القائمة
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    local cid = Player.PlayerData.citizenid
    if ActiveAnklets[cid] then
        TriggerClientEvent('evo-anklet:client:SetAnkletState', Player.PlayerData.source, true, {
            allowedZones = ActiveAnklets[cid].allowedZones
        })
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- 4. Live Voice Broadcast (بث صوتي مباشر - Bug/Wiretap عبر السوار)
-- ─────────────────────────────────────────────────────────────────────────────
-- يضع الضابط والمتهم في نفس قناة "مكالمة" (Call) بالـ pma-voice - منفصلة تماماً
-- عن قناة الراديو العادية عندهم، فما يخرجهم من الفريكونسي اللي هم فيه أصلاً.
-- مايكروفون المتهم يبقى مفتوح تلقائياً (بدون PTT)، ومايكروفون الضابط يبقى
-- مكتوم عن المتهم إلا وهو ضاغط G (يتحكم فيها ملف client/main.lua).

local ActiveBroadcasts = {} -- [citizenid] = { channel = number, officerSrc = number }
local usedChannels = {}
local BROADCAST_CHANNEL_BASE = 8000 -- نطاق قنوات مكالمات مخصص لتفادي التعارض مع أي مكالمات أخرى (فون مثلاً)

local function GetFreeBroadcastChannel()
    local channel = BROADCAST_CHANNEL_BASE
    while usedChannels[channel] do
        channel = channel + 1
    end
    usedChannels[channel] = true
    return channel
end

local function StopBroadcast(cid)
    local data = ActiveBroadcasts[cid]
    if not data then return end

    local targetPlayer = QBCore.Functions.GetPlayerByCitizenId(cid)
    if targetPlayer then
        TriggerClientEvent('evo-anklet:client:LeaveVoiceBroadcast', targetPlayer.PlayerData.source, true)
    end

    if GetPlayerName(data.officerSrc) then
        TriggerClientEvent('evo-anklet:client:LeaveVoiceBroadcast', data.officerSrc, false)
        TriggerClientEvent('evo-anklet:client:SetBroadcastUI', data.officerSrc, cid, false)
    end

    usedChannels[data.channel] = nil
    ActiveBroadcasts[cid] = nil
end

-- إيقاف البث تلقائياً عند خروج أي طرف (ضابط أو متهم) من السيرفر
AddEventHandler('playerDropped', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)

    if Player then
        local cid = Player.PlayerData.citizenid
        if ActiveBroadcasts[cid] then
            StopBroadcast(cid)
        end
    end

    for cid, data in pairs(ActiveBroadcasts) do
        if data.officerSrc == src then
            StopBroadcast(cid)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- 5. Actions & Management
-- ─────────────────────────────────────────────────────────────────────────────

-- تركيب السوار على لاعب
RegisterNetEvent('evo-anklet:server:AttachAnklet', function(targetServerId)
    local src = source
    if not IsAuthorized(src) then return end

    local TargetPlayer = QBCore.Functions.GetPlayer(targetServerId)
    if not TargetPlayer then return end

    local cid = TargetPlayer.PlayerData.citizenid
    local currentDate = os.date("%Y-%m-%d")
    local defaultEndDate = os.date("%Y-%m-%d", os.time() + (3 * 86400)) -- افتراضي 3 أيام

    ActiveAnklets[cid] = {
        targetSrc = targetServerId,
        firstname = TargetPlayer.PlayerData.charinfo.firstname,
        lastname = TargetPlayer.PlayerData.charinfo.lastname,
        date = currentDate,
        endDate = defaultEndDate,
        incidentId = "INC-0001",
        description = "Write the person's charge / and the reason for placing the tracking device",
        allowedZones = {},
        coords = GetEntityCoords(GetPlayerPed(targetServerId))
    }

    -- حفظ في قاعدة البيانات
    MySQL.Async.execute('INSERT INTO evo_anklets (citizenid, firstname, lastname, allowed_zones, description, incident_id, end_date, date) VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE end_date = ?', {
        cid, TargetPlayer.PlayerData.charinfo.firstname, TargetPlayer.PlayerData.charinfo.lastname, json.encode({}), "تم تركيب السوار الإلكتروني تحت التحقيق", "INC-0001", defaultEndDate, currentDate, defaultEndDate
    })

    -- تفعيل حلقة إرسال الإحداثيات لدى العميل
    TriggerClientEvent('evo-anklet:client:SetAnkletState', targetServerId, true, {
        allowedZones = {}
    })

    TriggerClientEvent('QBCore:Notify', src, "The electronic bracelet has been successfully installed.", "success")
    TriggerClientEvent('QBCore:Notify', targetServerId, "A tracking device has been fitted to your foot.", "error")
end)

-- تحديث وتعديل إعدادات السوار والقطاعات المسموحة والوصف من التيرمنل
RegisterNetEvent('evo-anklet:server:UpdateAnkletSettings', function(data)
    local src = source
    if not IsAuthorized(src) then return end

    local cid = data.citizenid
    if ActiveAnklets[cid] then
        local allowedJson = json.encode(data.allowedZones or {})

        ActiveAnklets[cid].allowedZones = data.allowedZones or {}
        ActiveAnklets[cid].description = data.description or ""
        ActiveAnklets[cid].incidentId = data.incidentId or ""
        ActiveAnklets[cid].endDate = data.endDate or ""

        -- تحديث قاعدة البيانات
        MySQL.Async.execute('UPDATE evo_anklets SET allowed_zones = ?, description = ?, incident_id = ?, end_date = ? WHERE citizenid = ?', {
            allowedJson, data.description, data.incidentId, data.endDate, cid
        })

        local targetPlayer = QBCore.Functions.GetPlayerByCitizenId(cid)
        if targetPlayer then
            TriggerClientEvent('evo-anklet:client:SetAnkletState', targetPlayer.PlayerData.source, true, {
                allowedZones = data.allowedZones or {}
            })
            TriggerClientEvent('QBCore:Notify', targetPlayer.PlayerData.source,"Your tracking device's restrictions and specified parts have been updated.", "primary")
        end

        TriggerClientEvent('QBCore:Notify', src, "Tracker device data has been successfully saved and updated", "success")
    end
end)

-- تنفيذ الأوامر المباشرة من اللوحة (Unlock, Shock, GPS, Broadcast)
RegisterNetEvent('evo-anklet:server:TriggerAction', function(data)
    local src = source
    if not IsAuthorized(src) then return end

    local cid = data.citizenid
    local action = data.action
    local targetPlayer = QBCore.Functions.GetPlayerByCitizenId(cid)

    if action == "unlock" then
        if ActiveBroadcasts[cid] then
            StopBroadcast(cid)
        end

        if targetPlayer then
            TriggerClientEvent('evo-anklet:client:SetAnkletState', targetPlayer.PlayerData.source, false, nil)
            TriggerClientEvent('QBCore:Notify', targetPlayer.PlayerData.source, "Your tracking bracelet has been removed.", "primary")
        end
        
        ActiveAnklets[cid] = nil
        MySQL.Async.execute('DELETE FROM evo_anklets WHERE citizenid = ?', { cid })
        TriggerClientEvent('QBCore:Notify', src, "The bracelet was removed from the suspect.", "success")

    elseif action == "shock" then
        if targetPlayer then
            TriggerClientEvent('evo-anklet:client:ApplyShock', targetPlayer.PlayerData.source)
            TriggerClientEvent('QBCore:Notify', src, "The lightning signal was sent.", "warn")
        else
            TriggerClientEvent('QBCore:Notify', src, "The suspect is not connected to the city.", "error")
        end

    elseif action == "gps" then
        if targetPlayer then
            local coords = GetEntityCoords(GetPlayerPed(targetPlayer.PlayerData.source))
            TriggerClientEvent('evo-anklet:client:SetGPSBlip', src, coords)
            TriggerClientEvent('QBCore:Notify', src, "The target location has been identified on the map.", "success")
        else
            TriggerClientEvent('QBCore:Notify', src, "The suspect is not connected to the city.", "error")
        end

    elseif action == "broadcast" then
        if ActiveBroadcasts[cid] and ActiveBroadcasts[cid].officerSrc == src then
            -- الضابط نفسه ضاغط إيقاف على بث شغّاله هو
            StopBroadcast(cid)
            TriggerClientEvent('evo-anklet:client:SetBroadcastUI', src, cid, false)
            TriggerClientEvent('QBCore:Notify', src, "The live audio broadcast has been stopped.", "primary")

        else
            if not targetPlayer then
                TriggerClientEvent('QBCore:Notify', src, "The suspect is not connected to the city.", "error")
                return
            end

            -- إذا كان هناك بث سابق مفعّل من ضابط آخر على نفس الهدف يتم إيقافه أولاً
            if ActiveBroadcasts[cid] then
                StopBroadcast(cid)
            end

            local channel = GetFreeBroadcastChannel()
            ActiveBroadcasts[cid] = { channel = channel, officerSrc = src }

            TriggerClientEvent('evo-anklet:client:JoinVoiceBroadcast', targetPlayer.PlayerData.source, channel, true)
            TriggerClientEvent('evo-anklet:client:JoinVoiceBroadcast', src, channel, false)

            TriggerClientEvent('evo-anklet:client:SetBroadcastUI', src, cid, true)
            TriggerClientEvent('QBCore:Notify', src, "A live audio stream with the target has been opened.", "success")
        end
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- 6. Items
-- ─────────────────────────────────────────────────────────────────────────────

QBCore.Functions.CreateUseableItem(Config.TerminalItem or "anklet_terminal", function(source)
    if IsAuthorized(source) then
        TriggerClientEvent('evo-anklet:client:OpenTerminal', source)
    end
end)
