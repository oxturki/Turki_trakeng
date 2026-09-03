let selectedCitizenId = null;
let suspectsData = [];
let activeAllowedZones = [];
let isBroadcasting = false;

// ─────────────────────────────────────────────────────────────────────────────
// 1. Initializers & Event Listeners
// ─────────────────────────────────────────────────────────────────────────────

document.addEventListener("DOMContentLoaded", function() {
    const mapBg = document.querySelector('.map-background-img');
    if (mapBg) {
        mapBg.style.backgroundImage = "url('map.png')";
        mapBg.style.backgroundSize = "cover";
        mapBg.style.backgroundPosition = "center";
    }
    
    initGeofenceGrid();
});

window.addEventListener('message', function(event) {
    const item = event.data;

    if (item.action === "openTerminal") {
        suspectsData = item.suspects || [];
        renderOverviewPage(suspectsData);
        document.getElementById('anklet-app').classList.remove('hidden');
    } 
    else if (item.action === "updateLiveMap" || item.action === "updateMapPositions") {
        updateLiveMapMarker(item.data);
    }
    else if (item.action === "setBroadcastState") {
        if (item.citizenid === selectedCitizenId) {
            setBroadcastButtonState(item.active);
        }
    }
});

// ─────────────────────────────────────────────────────────────────────────────
// 2. Render & Overview Logic
// ─────────────────────────────────────────────────────────────────────────────

function renderOverviewPage(list) {
    const container = document.getElementById('suspects-container');
    if (!container) return;
    
    container.innerHTML = '';
    clearMapMarkers();

    let onlineCount = 0;
    let offlineCount = 0;

    list.forEach(suspect => {
        if (suspect.online) onlineCount++;
        else offlineCount++;

        const row = document.createElement('div');
        row.className = 'suspect-row';
        row.innerHTML = `
            <span>${suspect.firstname || ''} ${suspect.lastname || ''}</span>
            <span><span class="status-tag ${suspect.online ? 'online' : 'offline'}"><i class="fa-solid fa-circle"></i> ${suspect.online ? 'Online' : 'Offline'}</span></span>
            <span>${suspect.allowedZones ? suspect.allowedZones.length + ' Sectors' : 'Los Santos Metro'}</span>
            <span><button class="eye-btn" onclick="openDetails('${suspect.citizenid}')" title="View Details"><i class="fa-solid fa-eye"></i></button></span>
        `;
        container.appendChild(row);

        if (suspect.coords) {
            updateLiveMapMarker({
                citizenid: suspect.citizenid,
                firstname: suspect.firstname,
                lastname: suspect.lastname,
                coords: suspect.coords
            });
        }
    });

    const onlineElem = document.getElementById('stat-online-count');
    const offlineElem = document.getElementById('stat-offline-count');
    if (onlineElem) onlineElem.innerText = onlineCount;
    if (offlineElem) offlineElem.innerText = offlineCount;
}

function filterSuspects() {
    const query = document.getElementById('suspect-search').value.toLowerCase();
    const filtered = suspectsData.filter(s => 
        (s.firstname && s.firstname.toLowerCase().includes(query)) ||
        (s.lastname && s.lastname.toLowerCase().includes(query)) ||
        (s.citizenid && s.citizenid.toLowerCase().includes(query))
    );
    renderOverviewPage(filtered);
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. Suspect Details & Interactive Geofencing Grid
// ─────────────────────────────────────────────────────────────────────────────

function openDetails(citizenId) {
    const suspect = suspectsData.find(s => s.citizenid === citizenId);
    if (!suspect) return;

    selectedCitizenId = citizenId;

    document.getElementById('detail-fname').innerText = suspect.firstname || '-';
    document.getElementById('detail-lname').innerText = suspect.lastname || '-';
    document.getElementById('detail-date').innerText = suspect.date || '-';
    document.getElementById('detail-cid').innerText = suspect.citizenid || '-';

    if (document.getElementById('detail-desc')) {
        document.getElementById('detail-desc').value = suspect.description || '';
    }
    if (document.getElementById('detail-incident')) {
        document.getElementById('detail-incident').value = suspect.incidentId || '';
    }
    if (document.getElementById('detail-enddate')) {
        document.getElementById('detail-enddate').value = suspect.endDate || '';
    }

    activeAllowedZones = suspect.allowedZones || [];
    renderGridState();
    setBroadcastButtonState(false);

    document.getElementById('page-overview').classList.add('hidden');
    document.getElementById('page-details').classList.remove('hidden');
}

function showOverview() {
    if (isBroadcasting) {
        // نوقف البث تلقائياً عند الخروج من صفحة التفاصيل حتى لا يبقى مفتوح بالخلفية
        triggerAction('broadcast');
    }

    selectedCitizenId = null;
    activeAllowedZones = [];
    resetGridState();
    document.getElementById('page-details').classList.add('hidden');
    document.getElementById('page-overview').classList.remove('hidden');
}

function setBroadcastButtonState(active) {
    isBroadcasting = active;
    const btn = document.getElementById('broadcast-btn');
    if (!btn) return;

    if (active) {
        btn.classList.add('active');
        btn.innerHTML = '<i class="fa-solid fa-stop"></i> Stop';
    } else {
        btn.classList.remove('active');
        btn.innerHTML = '<i class="fa-solid fa-tower-broadcast"></i> Broadcast';
    }
}

function initGeofenceGrid() {
    const gridLayer = document.getElementById('map-grid-layer');
    if (!gridLayer) return;

    gridLayer.innerHTML = '';
    for (let i = 0; i < 100; i++) {
        const cell = document.createElement('div');
        cell.className = 'grid-cell';
        cell.dataset.index = i;
        
        cell.addEventListener('click', function() {
            if (!selectedCitizenId) return;

            const index = parseInt(this.dataset.index);
            const foundIndex = activeAllowedZones.indexOf(index);

            if (foundIndex > -1) {
                activeAllowedZones.splice(foundIndex, 1);
            } else {
                activeAllowedZones.push(index);
            }
            
            renderGridState();
        });

        gridLayer.appendChild(cell);
    }
}

function renderGridState() {
    const cells = document.querySelectorAll('.grid-cell');
    cells.forEach(cell => {
        const index = parseInt(cell.dataset.index);
        if (activeAllowedZones.includes(index)) {
            cell.classList.add('allowed');
            cell.classList.remove('restricted');
        } else {
            cell.classList.remove('allowed');
            if (selectedCitizenId) {
                cell.classList.add('restricted');
            } else {
                cell.classList.remove('restricted');
            }
        }
    });

    renderSVGGeofence();
}

function resetGridState() {
    const cells = document.querySelectorAll('.grid-cell');
    cells.forEach(cell => {
        cell.classList.remove('allowed', 'restricted');
    });

    const svgLayer = document.getElementById('geofence-svg-layer');
    if (svgLayer) svgLayer.innerHTML = '';
}

function renderSVGGeofence() {
    const svgLayer = document.getElementById('geofence-svg-layer');
    if (!svgLayer) return;

    svgLayer.innerHTML = '';

    if (!selectedCitizenId) return;

    for (let i = 0; i < 100; i++) {
        const row = mathFloor(i / 10);
        const col = i % 10;

        const x = col * 10;
        const y = row * 10;

        const rect = document.createElementNS("http://www.w3.org/2000/svg", "rect");
        rect.setAttribute("x", `${x}%`);
        rect.setAttribute("y", `${y}%`);
        rect.setAttribute("width", "10%");
        rect.setAttribute("height", "10%");

        if (activeAllowedZones.includes(i)) {
            rect.setAttribute("fill", "rgba(16, 185, 129, 0.25)");
            rect.setAttribute("stroke", "rgba(16, 185, 129, 0.8)");
            rect.setAttribute("stroke-width", "1");
        } else {
            rect.setAttribute("fill", "rgba(239, 68, 68, 0.15)");
            rect.setAttribute("stroke", "rgba(239, 68, 68, 0.4)");
            rect.setAttribute("stroke-width", "0.5");
        }

        svgLayer.appendChild(rect);
    }
}

function mathFloor(val) {
    return Math.floor(val);
}

function saveSuspectSettings() {
    if (!selectedCitizenId) return;

    const description = document.getElementById('detail-desc') ? document.getElementById('detail-desc').value : '';
    const incidentId = document.getElementById('detail-incident') ? document.getElementById('detail-incident').value : '';
    const endDate = document.getElementById('detail-enddate') ? document.getElementById('detail-enddate').value : '';

    fetch(`https://${GetParentResourceName()}/updateSettings`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify({
            citizenid: selectedCitizenId,
            allowedZones: activeAllowedZones,
            description: description,
            incidentId: incidentId,
            endDate: endDate
        })
    });
}

// ─────────────────────────────────────────────────────────────────────────────
// 4. Live Map Positioning & Actions
// ─────────────────────────────────────────────────────────────────────────────

function updateLiveMapMarker(data) {
    if (!data || !data.coords) return;

    const mapLayer = document.getElementById('map-markers-layer');
    if (!mapLayer) return;

    let marker = document.getElementById(`marker-${data.citizenid}`);

    if (!marker) {
        marker = document.createElement('div');
        marker.id = `marker-${data.citizenid}`;
        marker.className = 'map-marker';
        marker.innerHTML = `<div class="marker-ping"></div><div class="marker-label">${data.firstname || 'Suspect'}</div>`;
        mapLayer.appendChild(marker);
    }

    const minX = -3700, maxX = 4500;
    const minY = -4000, maxY = 8000;

    const leftPercent = ((data.coords.x - minX) / (maxX - minX)) * 100;
    const topPercent = (100 - ((data.coords.y - minY) / (maxY - minY)) * 100);

    marker.style.left = `${Math.min(Math.max(leftPercent, 2), 98)}%`;
    marker.style.top = `${Math.min(Math.max(topPercent, 2), 98)}%`;
}

function clearMapMarkers() {
    const mapLayer = document.getElementById('map-markers-layer');
    if (mapLayer) mapLayer.innerHTML = '';
}

function triggerAction(actionName) {
    if (!selectedCitizenId) return;

    fetch(`https://${GetParentResourceName()}/triggerAction`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify({
            citizenid: selectedCitizenId,
            action: actionName
        })
    });

    if (actionName === 'unlock') {
        showOverview();
    }
}

function closeApp() {
    if (isBroadcasting) {
        triggerAction('broadcast');
    }

    document.getElementById('anklet-app').classList.add('hidden');
    fetch(`https://${GetParentResourceName()}/close`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify({})
    });
}

document.addEventListener('keyup', function(event) {
    if (event.key === 'Escape') {
        closeApp();
    }
});