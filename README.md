# Turki_trakeng

# 🔗 Anklet Tracking System

A professional **Electronic Ankle Monitoring System** for **QBCore** servers that simulates real-world police ankle tracking devices.

---

# ✨ Features

## 👮 Install Electronic Anklet

Authorized officers can install an electronic ankle monitor on any player directly through **qb-target**.

### Features

- 🎬 Installation animation
- ⏳ Progress bar
- 🔒 Job & rank restrictions
- ⚙️ Configurable via `Config.AllowedJobs`

---

# 📍 Live GPS Tracking

Monitor suspects in real time from the Terminal.

### Features

- Live position updates
- Interactive GTA V map
- Multiple officers can monitor the same suspect simultaneously
- Configurable update interval

---

# 🗺️ Geofencing System

Control where monitored suspects are allowed to go.

### Features

- 10×10 grid covering the entire GTA V map
- Select allowed sectors (Green)
- Restricted sectors (Red)
- Automatic violation detection

When a suspect leaves the allowed area:

- ⚠️ Suspect receives a warning
- 🚨 Officers receive an instant alert
- 📍 Red GPS blip appears at the violation location

Alerts can be restricted by:

```lua
Config.AlertMinGrade
```

---

# 💻 Terminal Controls

The monitoring terminal includes several real-time actions.

## ⚡ Shock

Immediately ragdolls the suspect for a configurable duration.

---

## 📡 GPS

Creates a temporary GPS blip on the suspect's location.

---

## 🔓 Unlock

Completely removes the ankle monitor.

This automatically stops:

- GPS Tracking
- Voice Broadcast
- Geofence Monitoring

---

## 🎙️ Live Voice Broadcast

Listen to the suspect and nearby players in real time.

### Features

- One-click monitoring
- Press **G** to talk back
- Does not interfere with existing radio systems
- Independent voice channel

---

# 📂 Case Management

Every monitored suspect has their own case file.

Stored information includes:

- Incident ID
- Description
- Installation Date
- Expiration Date

Everything can be edited directly from the Terminal.

---

# 💾 Persistent Database

Uses **oxmysql** for permanent storage.

Automatically restores after:

- Server restart
- Resource restart
- Player reconnect

Saved data includes:

- Active ankle monitors
- Allowed zones
- Case information
- Monitoring settings

---

# 🎨 Modern NUI

A modern dashboard inspired by professional police monitoring systems.

### Includes

- Dashboard overview
- Detailed suspect page
- Live search
- Online / Offline statistics
- Interactive GTA V map
- Live GPS updates

---

# 🔐 Permissions

Only authorized jobs can access the system.

Example:

```lua
Config.AllowedJobs = {
    police = 2,
    fib = 1,
    sheriff = 2
}
```

---

# ⚙️ Configuration

Everything is configurable:

- Allowed Jobs
- Minimum Alert Grade
- GPS Update Interval
- Shock Duration
- Voice Broadcast
- Grid Size
- Allowed Zones
- Blip Duration

---

# 🛠️ Dependencies

- QBCore
- oxmysql
- qb-target
- PolyZone (Optional)
- ox_lib (Recommended)

---

# 📦 Storage

The system stores:

- Active anklets
- GPS data
- Allowed sectors
- Case files
- Monitoring status
- Voice session state

---

# 🚔 Perfect For

- Police RP
- DOJ Servers
- Serious Roleplay
- Criminal Monitoring
- House Arrest Systems
- Investigation Units

---

# ⭐ Highlights

- ✅ Real-Time GPS Tracking
- ✅ Geofencing
- ✅ Live Voice Monitoring
- ✅ Case Management
- ✅ Modern Terminal UI
- ✅ Database Persistence
- ✅ Fully Configurable
- ✅ QBCore Ready
- ✅ Multiplayer Support
- ✅ Optimized Performance

---

## © License

This project is intended for FiveM QBCore servers.

Please do not redistribute or resell without permission from the author.
