local QBCore = exports['qb-core']:GetCoreObject()
local hasActiveAnklet = false
local allowedZones = {}

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. Target & Interactivity
-- ─────────────────────────────────────────────────────────────────────────────

exports['qb-target']:AddGlobalPlayer({
    options = {
        {
            type = "client",
            event = "evo-anklet:client:TargetAttach",
            icon = "fas fa-shield-halved",
            label = "Installing the tracking bracelet (Police)",
            job = Config.AllowedJobs,
        }
    },
    distance = 2.0
})

RegisterNetEvent('evo-anklet:client:TargetAttach', function(data)
    local targetPed = data.entity
    local targetServerId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(targetPed))

    if targetServerId == 0 then return end

    QBCore.Functions.Progressbar("attach_anklet", "The electronic bracelet is being fitted...", 3000, false, true, {
        disableMovement = true,
        disableCarMovement = true,
        disableMouse = false,
        disableCombat = true,
    }, {
        animDict = "clothingtie",
        anim = "try_tie_neutral_a",
        flags = 49,
    }, {}, {}, function()
        TriggerServerEvent('evo-anklet:server:AttachAnklet', targetServerId)
    end)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. Live Tracking Coords Updater & Geofencing Check
-- ─────────────────────────────────────────────────────────────────────────────

-- التحقق من خروج اللاعب عن نطاق القطاعات الخضراء المسموحة
local function CheckZoneBreach(coords)
    if not allowedZones then return false end

    -- حساب عدد القطاعات المحددة، إذا لم يتم تحديد أي قطاع يعتبر مسموح التنقل
    local zoneCount = 0
    for _ in pairs(allowedZones) do 
        zoneCount = zoneCount + 1 
    end
    if zoneCount == 0 then return false end

    local gridConfig = Config.Grid or { MinX = -3700.0, MaxX = 4500.0, MinY = -4000.0, MaxY = 8000.0, Rows = 10, Cols = 10 }
    
    local mapWidth = gridConfig.MaxX - gridConfig.MinX
    local mapHeight = gridConfig.MaxY - gridConfig.MinY

    local normX = (coords.x - gridConfig.MinX) / mapWidth
    local normY = (gridConfig.MaxY - coords.y) / mapHeight

    -- إذا خرج عن حدود خريطة قراند بالكامل
    if normX < 0.0 or normX > 1.0 or normY < 0.0 or normY > 1.0 then
        return true
    end

    local col = math.floor(normX * gridConfig.Cols)
    local row = math.floor(normY * gridConfig.Rows)
    
    -- ضمان عدم تجاوز حدود الشبكة 10x10
    if col >= gridConfig.Cols then col = gridConfig.Cols - 1 end
    if row >= gridConfig.Rows then row = gridConfig.Rows - 1 end

    local gridIndex = (row * gridConfig.Cols) + col

    -- التحقق بطريقة مرنة تشمل Array أو Key-Value Pairs
    for k, v in pairs(allowedZones) do
        if type(v) == "boolean" and v == true then
            if tonumber(k) == gridIndex then return false end
        elseif tonumber(v) == gridIndex or tostring(v) == tostring(gridIndex) then
            return false
        end
    end

    return true -- اللاعب متواجد في قطاع أحمر/غير مسموح
end

-- تفعيل أو إيقاف تتبع الشخصية عند تركيب أو فك السوار أو تحديث المناطق
RegisterNetEvent('evo-anklet:client:SetAnkletState', function(state, data)
    hasActiveAnklet = state
    
    if data and data.allowedZones then
        allowedZones = data.allowedZones
    else
        allowedZones = {}
    end

    if hasActiveAnklet then
        -- التأكد من عدم تكرار الحلقة أكثر من مرة
        if not LocalPlayer.state.ankletLoopRunning then
            LocalPlayer.state.ankletLoopRunning = true

            CreateThread(function()
                local lastAlertTime = 0

                while hasActiveAnklet do
                    local ped = PlayerPedId()
                    local coords = GetEntityCoords(ped)
                    
                    -- 1. إرسال الإحداثيات الحية للسيرفر
                    TriggerServerEvent('evo-anklet:server:UpdateLocation', {
                        x = coords.x,
                        y = coords.y,
                        z = coords.z,
                        heading = GetEntityHeading(ped)
                    })

                    -- 2. التحقق من اختراق النطاق المسموح به إلكترونياً
                    if CheckZoneBreach(coords) then
                        local currentTime = GetGameTimer()
                        if currentTime - lastAlertTime > 10000 then -- تنبيه كل 10 ثوانٍ
                            lastAlertTime = currentTime
                            QBCore.Functions.Notify("Warning: You have stepped outside the area allowed by the bracelet!", "error")
                            
                            TriggerServerEvent('evo-anklet:server:ZoneBreachAlert', {
                                x = coords.x,
                                y = coords.y,
                                z = coords.z
                            }, "Exceeding the permitted area")
                        end
                    end
                    
                    Wait((Config.UpdateInterval or 3) * 1000)
                end

                LocalPlayer.state.ankletLoopRunning = false
            end)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- 3. Terminal & NUI Map Broadcast Handling
-- ─────────────────────────────────────────────────────────────────────────────

-- فتح لوحة التحكم Terminal
RegisterNetEvent('evo-anklet:client:OpenTerminal', function()
    QBCore.Functions.TriggerCallback('evo-anklet:server:GetAnkletList', function(list)
        SetNuiFocus(true, true)
        SendNUIMessage({
            action = "openTerminal",
            suspects = list
        })
    end)
end)

-- استقبال تحديثات خريطة البث المباشر داخل اللابتوب
RegisterNetEvent('evo-anklet:client:UpdateLiveMap', function(trackingData)
    SendNUIMessage({
        action = "updateLiveMap",
        data = trackingData
    })
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- 4. Actions, Alerts & Notifications
-- ─────────────────────────────────────────────────────────────────────────────

-- استقبال تنبيه خرق المنطقة للضباط المصرّح لهم
RegisterNetEvent('evo-anklet:client:PlayBreachAlert', function(suspectName, coords, reason)
    if Config.PlayAlertSound then
        PlaySoundFrontend(-1, "NAV_LEFT_RIGHT", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
    end
    
    QBCore.Functions.Notify("alert: " .. suspectName .. "He violated his designated area!", "error")

    local alertBlip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(alertBlip, 452)
    SetBlipScale(alertBlip, 1.2)
    SetBlipColour(alertBlip, 1)
    BeginTextCommandSetBlipName("STRING")
    AddTextComponentString("Alert: Violation of the Suwar area ("..suspectName..")")
    EndTextCommandSetBlipName(alertBlip)

    SetTimeout(15000, function()
        if DoesBlipExist(alertBlip) then
            RemoveBlip(alertBlip)
        end
    end)
end)

-- استقبال تأثير الصعق
RegisterNetEvent('evo-anklet:client:ApplyShock', function()
    local ped = PlayerPedId()
    local duration = (Config.ShockDuration or 5) * 1000
    SetPedToRagdoll(ped, duration, duration, 0, true, true, false)
    QBCore.Functions.Notify("I received a warning electric shock from the bracelet!", "error")
end)

-- وضع علامة GPS على خريطة الرادار
RegisterNetEvent('evo-anklet:client:SetGPSBlip', function(coords)
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, 161)
    SetBlipScale(blip, 1.0)
    SetBlipColour(blip, 1)
    BeginTextCommandSetBlipName("STRING")
    AddTextComponentString("The purpose of the electronic bracelet")
    EndTextCommandSetBlipName(blip)
    
    QBCore.Functions.Notify("The target location on the map was successfully identified.", "success")

    SetTimeout(60000, function()
        if DoesBlipExist(blip) then
            RemoveBlip(blip)
        end
    end)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- 5. Live Voice Broadcast (بث صوتي مباشر بين الضابط والمتهم عبر السوار)
-- ─────────────────────────────────────────────────────────────────────────────
-- نستخدم نظام "المكالمات" (Call) بالـ pma-voice وليس نظام "الراديو" (Radio):
-- • المكالمات مايكروفونها مفتوح تلقائياً بدون الحاجة لضغط PTT (زي مكالمة هاتف)
--   وهذا يخلي الضابط يسمع المتهم ومن حوله فور ما يتكلم، بدون أي تدخل منه.
-- • قناة المكالمة منفصلة تماماً عن قناة الراديو، فما تأثر على فريكونسي
--   المتهم أو الضابط الأصلي إطلاقاً (يبقون على راديوهم زي ما هو).
-- • صوت الضابط نفسه يبقى مكتوم عن المتهم افتراضياً، ولا يوصله إلا وهو
--   ضاغط مفتاح G (مثل زر التحدث بجهاز التعقب).

local isOnBroadcastCall = false -- true فقط عند الضابط أثناء بث نشط

RegisterKeyMapping('+anklet_talk', 'Speaking via the tracking device (live streaming)', 'keyboard', 'G')

RegisterCommand('+anklet_talk', function()
    if isOnBroadcastCall then
        exports['pma-voice']:resetProximityCheck()
    end
end, false)

RegisterCommand('-anklet_talk', function()
    if isOnBroadcastCall then
        exports['pma-voice']:overrideProximityCheck(function() return false end)
    end
end, false)

RegisterNetEvent('evo-anklet:client:JoinVoiceBroadcast', function(channel, isSuspect)
    exports['pma-voice']:addPlayerToCall(channel)

    if not isSuspect then
        -- الضابط: يسمع المكالمة دائماً، لكن صوته مكتوم افتراضياً حتى يضغط G
        isOnBroadcastCall = true
        exports['pma-voice']:overrideProximityCheck(function() return false end)
    end
end)

RegisterNetEvent('evo-anklet:client:LeaveVoiceBroadcast', function(isSuspect)
    exports['pma-voice']:removePlayerFromCall()

    if not isSuspect then
        isOnBroadcastCall = false
        exports['pma-voice']:resetProximityCheck()
    end
end)

-- تحديث شكل زر البرودكاست داخل اللابتوب (Stop / أحمر عند التفعيل)
RegisterNetEvent('evo-anklet:client:SetBroadcastUI', function(citizenId, state)
    SendNUIMessage({
        action = "setBroadcastState",
        citizenid = citizenId,
        active = state
    })
end)

-- إيقاف البث تلقائياً إذا توقف المورد أثناء بث نشط (تحديث/إعادة تشغيل)
AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        exports['pma-voice']:removePlayerFromCall()
        if isOnBroadcastCall then
            exports['pma-voice']:resetProximityCheck()
            isOnBroadcastCall = false
        end
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- 6. NUI Callbacks
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNUICallback('close', function(_, cb)
    SetNuiFocus(false, false)
    cb('ok')
end)

RegisterNUICallback('triggerAction', function(data, cb)
    TriggerServerEvent('evo-anklet:server:TriggerAction', data)
    cb('ok')
end)

RegisterNUICallback('updateSettings', function(data, cb)
    TriggerServerEvent('evo-anklet:server:UpdateAnkletSettings', data)
    cb('ok')
end)
