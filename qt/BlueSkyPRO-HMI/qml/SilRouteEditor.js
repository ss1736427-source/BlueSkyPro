// Isolated V-FLT draft editing. Never pass this projection to RouteController's
// canonical load/validation API. All edits retain mission identity and require revalidation.
// QML QVariantList is indexable but is not necessarily a native JS Array.
function toArray(value) {
    if (!value || (typeof value !== "object" && !Array.isArray(value))) return null
    var n = Number(value.length)
    if (!Number.isInteger(n) || n < 0 || n > 200000) return null
    var out = []
    for (var i = 0; i < n; ++i) {
        if (value[i] === undefined || value[i] === null) return null
        out.push(value[i])
    }
    return out
}

function normalizeRoute(route) {
    if (!route) return null
    var points = toArray(route.waypoints)
    if (!points || points.length < 2) return null
    var result = Object.assign({}, route)
    result.waypoints = points
    if (route.segments !== undefined) {
        var segments = toArray(route.segments)
        if (!segments) return null
        result.segments = segments
    }
    return result
}

function bearing(a, b) {
    var rad = Math.PI / 180
    var lat1 = Number(a.latitudeDeg) * rad, lat2 = Number(b.latitudeDeg) * rad
    var delta = (Number(b.longitudeDeg) - Number(a.longitudeDeg)) * rad
    if (distance(a,b) < 0.01) return NaN
    return (Math.atan2(Math.sin(delta)*Math.cos(lat2),
        Math.cos(lat1)*Math.sin(lat2)-Math.sin(lat1)*Math.cos(lat2)*Math.cos(delta))/rad+360)%360
}

function clone(value) { return JSON.parse(JSON.stringify(value)) }

function sameRevision(a, b) {
    return !!a && !!b && String(a.routeId) === String(b.routeId)
            && String(a.routeVersion) === String(b.routeVersion)
            && String(a.calculationInputVersion) === String(b.calculationInputVersion)
            && String(a.missionId) === String(b.missionId)
            && String(a.missionVersion) === String(b.missionVersion)
}

function distance(a, b) {
    var rad = Math.PI / 180
    var x = Math.sin((b.latitudeDeg-a.latitudeDeg)*rad/2)
    var y = Math.sin((b.longitudeDeg-a.longitudeDeg)*rad/2)
    var h = x*x + Math.cos(a.latitudeDeg*rad)*Math.cos(b.latitudeDeg*rad)*y*y
    return 12742017.6 * Math.asin(Math.sqrt(Math.min(1, Math.max(0, h))))
}

function interpolate(a, b, t) {
    var rad = Math.PI/180
    function unit(p) {
        var lat = p.latitudeDeg*rad, lon = p.longitudeDeg*rad
        return [Math.cos(lat)*Math.cos(lon), Math.cos(lat)*Math.sin(lon), Math.sin(lat)]
    }
    var u = unit(a), v = unit(b)
    var omega = Math.acos(Math.max(-1, Math.min(1, u[0]*v[0]+u[1]*v[1]+u[2]*v[2])))
    if (omega < 1e-10 || Math.PI-omega < 1e-8) return null
    var x = Math.sin((1-t)*omega)/Math.sin(omega), y = Math.sin(t*omega)/Math.sin(omega)
    var p = [x*u[0]+y*v[0],x*u[1]+y*v[1],x*u[2]+y*v[2]]
    return {latitudeDeg: Math.atan2(p[2],Math.hypot(p[0],p[1]))/rad,
            longitudeDeg: Math.atan2(p[1],p[0])/rad}
}

function edit(route, operation, revision) {
    route = normalizeRoute(route)
    if (!route || route.generatorId !== "MT01-SIL-PREVIEW"
            || !Array.isArray(route.waypoints) || route.waypoints.length < 2
            || !Array.isArray(route.segments) || route.segments.length+1 !== route.waypoints.length)
        return null
    var draft = clone(route), points = draft.waypoints, oldSegments = draft.segments
    var index = points.findIndex(function(p) {return String(p.waypointId) === String(operation.id)})
    var selected = "", speeds = oldSegments.map(function(s) {return Number(s.nominalSpeedMps)})
    if (speeds.some(function(v) {return !Number.isFinite(v) || v <= 0})) return null
    if (operation.kind === "insert") {
        if (points.length >= 10000) return null
        var progress = Number(operation.progress), axes = [0]
        if (!Number.isFinite(progress) || progress <= 0 || progress >= 1) return null
        for (var k = 1; k < points.length; ++k)
            axes.push(axes[k-1]+distance(points[k-1],points[k]))
        var along = progress*axes[axes.length-1], leg = 0
        while (leg+1 < axes.length-1 && axes[leg+1] < along) ++leg
        if (along-axes[leg] < 0.1 || axes[leg+1]-along < 0.1) return null
        var f = (along-axes[leg])/(axes[leg+1]-axes[leg])
        var pos = interpolate(points[leg],points[leg+1],f)
        if (!pos) return null
        var alt = Number(points[leg].altitudeM)
                  +(Number(points[leg+1].altitudeM)-Number(points[leg].altitudeM))*f
        selected = "SIL-MANDATORY-"+revision
        points.splice(leg+1, 0, {waypointId:selected, latitudeDeg:pos.latitudeDeg,
                                  longitudeDeg:pos.longitudeDeg, altitudeM:alt,
                                  altitudeReference:"AGL", mandatory:true})
        speeds.splice(leg+1,0,speeds[leg])
    } else {
        if (index < 0) return null
        var p = points[index]
        selected = String(p.waypointId)
        if (operation.kind === "position") {
            if (index === 0 || index === points.length-1) return null
            var lat = Number(operation.latitude), lon = Number(operation.longitude)
            if (!Number.isFinite(lat) || Math.abs(lat)>90 || !Number.isFinite(lon) || Math.abs(lon)>180
                    || (lat === p.latitudeDeg && lon === p.longitudeDeg)) return null
            p.latitudeDeg=lat; p.longitudeDeg=lon
        } else if (operation.kind === "altitude") {
            var h = Number(operation.altitude), c = draft.constraints || {}
            if (index === 0 || index === points.length-1 || !Number.isFinite(h)
                    || h < Number(c.minimumAltitudeM) || h > Number(c.maximumAltitudeM)
                    || h === Number(p.altitudeM)) return null
            p.altitudeM=h
        } else if (operation.kind === "mandatory") {
            if (index === 0 || index === points.length-1 || p.mandatory === !!operation.value) return null
            p.mandatory=!!operation.value
        } else return null
    }
    // Rebuild only the draft horizontal chain and scenario speed caps.
    // Turn/coverage/energy/airspace results are invalid after manual edits.
    draft.segments = []
    for (var i = 1; i < points.length; ++i) {
        var d = distance(points[i-1],points[i])
        if (!Number.isFinite(d) || d < 0.1) return null
        draft.segments.push({segmentId:"SIL-DRAFT-"+revision+"-"+i,
            fromWaypointId:String(points[i-1].waypointId),toWaypointId:String(points[i].waypointId),
            distanceM:d,nominalSpeedMps:speeds[i-1]})
    }
    draft.routeVersion = String(route.routeVersion).split("-draft-")[0]+"-draft-"+revision
    draft.calculationInputVersion = String(route.calculationInputVersion).split("-draft-")[0]+"-draft-"+revision
    draft.trajectoryGeometryComplete = false
    draft.manualDraft = true
    delete draft.speedProfile
    return {route:draft, selected:selected}
}


// Only a non-authoritative connector sketch. The current mission model supplies
// a planned takeoff but has no separate landing site; return is an explicit
// assumption, not a flight path, and must not enter RouteController.
function transitSketch(route, missionJson) {
    if (!route || route.generatorId !== "MT01-SIL-PREVIEW" || !route.waypoints || route.waypoints.length < 2)
        return null
    var model
    try { model = JSON.parse(missionJson) } catch (e) { return null }
    var o = model.origin
    if (!o || o.originKind !== "PLANNED_TAKEOFF" || o.coordinateReferenceSystem !== "EPSG:4326"
            || !Number.isFinite(o.longitudeDeg) || !Number.isFinite(o.latitudeDeg)
            || Math.abs(o.longitudeDeg) > 180 || Math.abs(o.latitudeDeg) > 90) return null
    var first = route.waypoints[0], last = route.waypoints[route.waypoints.length-1]
    var departureM = distance(o,first), returnM = distance(last,o)
    if (!Number.isFinite(departureM) || !Number.isFinite(returnM)) return null
    return {origin: [o.longitudeDeg,o.latitudeDeg], departureM:departureM, returnM:returnM,
            evidenceClass:"UNVALIDATED_RETURN_TO_TAKEOFF_ASSUMPTION"}
}


// A connector is specific to a pad, the exact visual DEM revision and the SIL
// flight envelope. It is never appended to the editable coverage waypoints.
function transitRequest(route, sketch, reference, visual, following) {
    if (!sketch || !visual || !visual.samples || !following || !route || !route.constraints) return null
    var limits = route.terrainFollowing
    if (!limits || limits.policyId !== "MAVIC-3E-SIL-TERRAIN-1"
            || limits.evidenceClass !== "DERIVED_SCENARIO") return null
    var work = estimateVirtualRoutePerformance(route,reference,
                    following.status==="CANDIDATE" ? following.speedMps : null)
    if (!work) return null
    var payload = visualRouteElevationPayload(route,visual)
    if (!payload.points.length) return null
    var first = payload.points[0], last = payload.points[payload.points.length-1]
    function aligned(p,w) {
        return Math.abs(p[0]-w.longitudeDeg)<1e-8 && Math.abs(p[1]-w.latitudeDeg)<1e-8
    }
    if (!aligned(first,route.waypoints[0]) || !aligned(last,route.waypoints[route.waypoints.length-1])) return null
    var req = {padLon:sketch.origin[0],padLat:sketch.origin[1],
        firstLon:first[0],firstLat:first[1],firstZ:first[2],
        lastLon:last[0],lastLat:last[1],lastZ:last[2],
        clearance:route.constraints.minimumClearanceM, ceiling:route.constraints.maximumAltitudeM,
        speed:Math.min(work.rows[0].speedMps,work.rows[work.rows.length-1].speedMps,limits.maxSpeedMps),
        climb:limits.maxClimbMps,descent:limits.maxDescentMps,acceleration:limits.maxVerticalAccelerationMps2}
    for (var field in req) if (!Number.isFinite(req[field])) return null
    if (req.speed<limits.minSpeedMps || req.clearance<=0 || req.ceiling<req.clearance) return null
    req.key = JSON.stringify([payload.key,visual.snapshotId,payload.mode,work.passportRevision,req])
    return req
}

function currentTransit(req, result) {
    if (!req || !result || result.key!==req.key || result.status!=="CANDIDATE"
            || result.evidenceClass!=="VISUAL_ONLY") return null
    function valid(leg,reverse) {
        if (!leg || !leg.points || leg.points.length<2 || leg.points.length>2000
                || !Number.isFinite(leg.transitionAglM) || leg.transitionAglM<=0) return false
        var pts=leg.points, last=pts[pts.length-1]
        var pad=reverse ? last : pts[0], wp=reverse ? pts[0] : last
        if (pad.longitudeDeg!==req.padLon || pad.latitudeDeg!==req.padLat || pad.elevationM!==pad.groundM
                || wp.longitudeDeg!==(reverse?req.lastLon:req.firstLon)
                || wp.latitudeDeg!==(reverse?req.lastLat:req.firstLat)
                || Math.abs(wp.elevationM-(reverse?req.lastZ:req.firstZ))>1e-6) return false
        for (var i=0;i<pts.length;i++) {
            var p=pts[i]
            if (!Number.isFinite(p.elevationM) || !Number.isFinite(p.groundM)
                    || !Number.isFinite(p.latitudeDeg) || !Number.isFinite(p.longitudeDeg)
                    || !Number.isFinite(p.distanceM) || !Number.isFinite(p.elapsedS)
                    || p.elevationM<p.groundM || p.elevationM-p.groundM>req.ceiling+1e-6
                    || (i>0 && (p.elapsedS<=pts[i-1].elapsedS || p.distanceM<pts[i-1].distanceM))) return false
        }
        return pts[0].elapsedS===0 && pts[0].distanceM===0
            && last.elapsedS===leg.durationS && last.distanceM===leg.distanceM
    }
    return valid(result.departure,false) && valid(result.recovery,true) ? result : null
}

function transitReason(code) {
    var prefix = code.indexOf("RETURN_")===0 ? "ВОЗВРАТ" : code.indexOf("OUT_")===0 ? "ВЗЛЁТ" : "ВЫЛЕТ И ВОЗВРАТ"
    var reason = code.replace(/^(RETURN_|OUT_)/,"")
    var labels = {LOADING:"ПРОВЕРКА ЗДАНИЙ И DEM",PAD_BLOCKED:"ПЛОЩАДКА ПЕРЕКРЫТА",
        WAYPOINT_BLOCKED:"ПРЕПЯТСТВИЕ У ТОЧКИ",WAYPOINT_LIMIT:"ВЫСОТА ТОЧКИ ВНЕ ПРЕДЕЛОВ",
        AGL_LIMIT:"ПРЕВЫШЕН ПРЕДЕЛ AGL",UNKNOWN_HEIGHT:"НЕИЗВЕСТНА ВЫСОТА ЗДАНИЯ",
        BUILDINGS_GAP:"НЕТ ПОКРЫТИЯ ЗДАНИЯМИ",DEM_GAP:"НЕПОЛНЫЙ DEM",AREA_LIMIT:"ЛИМИТ ОБЛАСТИ",
        DEM_FOOTPRINT_GAP:"НЕТ DEM ПОД ЗДАНИЕМ",TIMEOUT:"ИСТЕКЛО ВРЕМЯ ЗАГРУЗКИ",
        INVALID_INPUT:"НЕТ ДАННЫХ ДЛЯ РАСЧЁТА",KEY_MISSING:"НЕТ КЛЮЧА MAPTILER"}
    return prefix+" · "+(labels[reason] || reason)
}

function transitPosition(route,performance,elapsed,returning) {
    var rows=performance.rows, end=rows[rows.length-1]
    var leg=returning ? performance.transit.recovery : performance.transit.departure
    var at=elapsed-(returning ? end.elapsedS : 0)
    var pts=leg.points, hi=1
    while (hi<pts.length-1 && pts[hi].elapsedS<at) ++hi
    var a=pts[hi-1], b=pts[hi], dt=b.elapsedS-a.elapsedS
    var t=Math.max(0,Math.min(1,(at-a.elapsedS)/dt))
    function mix(x,y) {return x+t*(y-x)}
    var dist=(returning ? end.distanceM : 0)+mix(a.distanceM,b.distanceM)
    return {routeVersion:String(route.routeVersion),routeId:String(route.routeId),
            inputVersion:String(route.calculationInputVersion),missionId:String(route.missionId),
            phase:returning ? "ВОЗВРАТ" : "ВЫЛЕТ",headingDeg:bearing(a,b),
            speedMps:(b.distanceM-a.distanceM)/dt, distanceM:dist,elapsedS:elapsed,
            latitudeDeg:mix(a.latitudeDeg,b.latitudeDeg),longitudeDeg:mix(a.longitudeDeg,b.longitudeDeg),
            progress:dist/performance.distanceM,
            altitudeM:mix(a.elevationM-a.groundM,b.elevationM-b.groundM),
            remainingPercent:Math.max(0,100*(1-performance.powerW*elapsed/(3600*performance.batteryWh)))}
}

// Representative, no-wind route estimate. The only supported passport fixture
// is the bound MT-01 Mavic 3E; it is never an approved vehicle/energy model.
// Constant speed on each leg, capped by a matching terrain-following candidate;
// average reference consumption = battery Wh / published reference duration.
// Includes both connectors only with a current SIL plan. No dwell, payload, wind or ageing.
// A depleted battery remains depleted; excess energy demand is not hidden.
function estimateVirtualRoutePerformance(route, reference, terrainSpeedMps, transit) {
    if (!route || route.generatorId !== "MT01-SIL-PREVIEW" || !reference
            || !reference.vehicle || !reference.passport
            || reference.vehicle.vehicleId !== "SIL-MAVIC-3E"
            || reference.vehicle.recordOrigin !== "SIL_FIXTURE"
            || reference.vehicle.configurationId !== "MAVIC-3E-STANDARD"
            || reference.vehicle.referenceModelId !== "DJI-MAVIC-3E")
        return null
    var passport = reference.passport
    var battery = Number(passport.batteryEnergyWh)
    var duration = Number(passport.referenceFlightTimeMin) * 60
    var maximum = Number(passport.maximumHorizontalSpeedMps)
    if (!(battery > 0) || !Number.isFinite(battery) || !(duration > 0) || !Number.isFinite(duration)
            || !(maximum > 0) || !Number.isFinite(maximum)) return null
    var points = toArray(route.waypoints), segments = toArray(route.segments)
    if (!points || !segments || points.length < 2 || segments.length !== points.length-1) return null
    var cap = Number(terrainSpeedMps)
    var useTerrainCap = terrainSpeedMps !== null && terrainSpeedMps !== undefined
        && Number.isFinite(cap) && cap > 0
    var powerW = battery * 3600 / duration
    var rows = [], elapsed = 0, distanceM = 0
    if (transit) {
        elapsed = transit.departure.durationS
        distanceM = transit.departure.distanceM
    }
    function row(id, speed) {
        var consumptionWh = powerW * elapsed / 3600
        return {waypointId:String(id), speedMps:speed, elapsedS:elapsed,
                distanceM:distanceM, consumptionWh:consumptionWh,
                remainingPercent:Math.max(0, 100*(1-consumptionWh/battery)),
                requiredPercent:100*consumptionWh/battery}
    }
    for (var i = 0; i < segments.length; ++i) {
        var a = points[i], b = points[i+1], leg = segments[i]
        if (!a.waypointId || !b.waypointId || String(leg.fromWaypointId) !== String(a.waypointId)
                || String(leg.toWaypointId) !== String(b.waypointId)) return null
        var nominal = Number(leg.nominalSpeedMps), length = distance(a,b)
        if (!Number.isFinite(nominal) || nominal <= 0 || !Number.isFinite(length) || length <= 0) return null
        var speed = Math.min(nominal, maximum, useTerrainCap ? cap : maximum)
        if (i === 0) rows.push(row(a.waypointId, speed))
        elapsed += length/speed
        distanceM += length
        if (!Number.isFinite(elapsed) || !Number.isFinite(distanceM)) return null
        rows.push(row(b.waypointId, speed))
    }
    var coverageDistanceM = distanceM-rows[0].distanceM
    if (transit) {
        elapsed += transit.recovery.durationS
        distanceM += transit.recovery.distanceM
    }
    var last = row("",0)
    return {transit:transit || null, coverageDistanceM:coverageDistanceM,
            modelId:"MAVIC-3E-SIL-REFERENCE-ENERGY-001",
            evidenceClass:"DERIVED_SCENARIO", routeId:String(route.routeId),
            routeVersion:String(route.routeVersion), inputVersion:String(route.calculationInputVersion),
            missionId:String(route.missionId), passportRevision:String(passport.revision || ""),
            sourceReference:String(passport.sourceReference || ""), windAssumption:"ZERO_WIND",
            batteryWh:battery, powerW:powerW, terrainCapUsed:useTerrainCap,
            durationS:elapsed, distanceM:distanceM, consumptionWh:last.consumptionWh,
            requiredPercent:last.requiredPercent, remainingPercent:last.remainingPercent, rows:rows}
}


// Display-only UTC schedule. The V-FLT estimate covers the coverage route, so
// TOT=ETD only in that preview; there is no departure/landing timing evidence.
function formatElapsedHms(seconds) {
    if (!Number.isFinite(seconds) || seconds < 0) return "—"
    var n = Math.round(seconds)
    function pad(v) { return v < 10 ? "0"+v : String(v) }
    return pad(Math.floor(n/3600))+":"+pad(Math.floor(n%3600/60))+":"+pad(n%60)
}
function formatUtcClock(ms, referenceMs) {
    if (!Number.isFinite(ms)) return "—"
    var d = new Date(ms)
    if (!Number.isFinite(d.getTime())) return "—"
    var iso = d.toISOString(), out = iso.substring(11,16)
    if (Number.isFinite(referenceMs)) {
        var day = Math.floor(ms/86400000)-Math.floor(referenceMs/86400000)
        if (day > 0) out += " +" + day
    }
    return out
}
function calculatedSchedule(etdUtc, durationS, endUtc, coverageOnly) {
    var start = Date.parse(String(etdUtc || "")), end = Date.parse(String(endUtc || ""))
    var duration = Number(durationS)
    // Require explicit UTC rather than local browser time.
    if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/.test(String(etdUtc || ""))
            || !Number.isFinite(start) || !Number.isFinite(duration) || duration <= 0) return null
    var eta = start+duration*1000
    if (!Number.isFinite(eta) || !Number.isFinite(new Date(eta).getTime())) return null
    return {etd:formatUtcClock(start),tot:coverageOnly ? formatUtcClock(start) : "—",
            trip:formatElapsedHms(duration),eta:formatUtcClock(eta,start),
            startMs:start,etaMs:eta,durationS:duration,
            insideWindow:/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/.test(String(endUtc || ""))
                && Number.isFinite(end) && end > start && eta <= end}
}
function performanceMatchesRoute(route, performance) {
    return !!route && !!performance && route.generatorId === "MT01-SIL-PREVIEW"
        && performance.evidenceClass === "DERIVED_SCENARIO"
        && String(route.routeId) === String(performance.routeId)
        && String(route.routeVersion) === String(performance.routeVersion)
        && String(route.calculationInputVersion) === String(performance.inputVersion)
        && String(route.missionId) === String(performance.missionId)
        && route.waypoints && performance.rows && route.waypoints.length === performance.rows.length
}
// Explain the terrain gate only for the current route revision. This text
// never participates in eligibility, simulation admission or mission release.
function localPreviewTerrainReason(diagnostic) {
    if (!diagnostic || !diagnostic.matchesRoute)
        return "ОЖИДАНИЕ ПРОФИЛЯ РЕЛЬЕФА"
    var state = String(diagnostic.profileStatus || "")
    if (state.indexOf("FAILED") === 0 || state.indexOf("REQUEST_REJECTED") === 0
            || state === "MAPTILER_CREDENTIAL_NOT_CONFIGURED" || state === "TERRAIN_SERVICE_UNAVAILABLE")
        return "ОШИБКА ПРОФИЛЯ РЕЛЬЕФА"
    if (state !== "READY_VISUAL_ONLY")
        return "ОЖИДАНИЕ ПРОФИЛЯ РЕЛЬЕФА"
    switch (String(diagnostic.followingStatus || "")) {
    case "DURATION_CONFLICT": return "ПРЕВЫШЕН ЛИМИТ ВРЕМЕНИ"
    case "SPEED_CONFLICT": return "ЛИМИТ ВЕРТИКАЛЬНОЙ ДИНАМИКИ"
    case "ALTITUDE_CONFLICT": return "ПРЕВЫШЕН ЛИМИТ ВЫСОТЫ"
    case "MAPPING_ALTITUDE_CONFLICT": return "ТРЕБУЕТСЯ ПЕРЕРАСЧЁТ GSD"
    case "CANDIDATE": return "ОЖИДАНИЕ РАСЧЁТА С РЕЛЬЕФОМ"
    default: return "ОГИБАНИЕ НЕ РАССЧИТАНО"
    }
}

// Display-only heights from the native DEM profile; no route admission.
function elevationRevisionKey(route) {
    if (!route || route.generatorId !== "MT01-SIL-PREVIEW"
            || !route.missionId || !route.routeId || !route.routeVersion || !route.calculationInputVersion)
        return ""
    return JSON.stringify([String(route.missionId),String(route.routeId),
                           String(route.routeVersion),String(route.calculationInputVersion)])
}
function visualRouteElevationPayload(route, profile) {
    function unavailable(reason) { return {version:"",key:"",mode:"",points:[],reason:reason} }
    var key = elevationRevisionKey(route)
    if (!key) return unavailable("NO_PREVIEW")
    if (!profile || profile.status !== "READY_VISUAL_ONLY")
        return unavailable("PROFILE_NOT_READY")
    if (String(profile.missionId) !== String(route.missionId)
            || String(profile.routeId) !== String(route.routeId)
            || String(profile.routeVersion) !== String(route.routeVersion)
            || String(profile.inputVersion) !== String(route.calculationInputVersion))
        return unavailable("PROFILE_REVISION_MISMATCH")
    if (!String(profile.snapshotId || "").startsWith("MAPTILER-VISUAL-SHA256:"))
        return unavailable("PROFILE_SNAPSHOT_INVALID")
    var samples = toArray(profile.samples)
    if (!samples || samples.length < 2 || samples.length > 100000)
        return unavailable("PROFILE_SAMPLES_INVALID")
    var candidate = profile.followingStatus === "CANDIDATE"
    var altitudeField = candidate ? "followingElevationM" : "visualTrajectoryElevationM"
    var points = []
    for (var i=0; i<samples.length; ++i) {
        var p = samples[i]
        if (p.evidenceClass !== "VISUAL_ONLY" || String(p.snapshotId) !== String(profile.snapshotId))
            return unavailable("PROFILE_SNAPSHOT_INVALID")
        if (!Number.isFinite(p.longitudeDeg) || Math.abs(p.longitudeDeg)>180
                || !Number.isFinite(p.latitudeDeg) || Math.abs(p.latitudeDeg)>85.051129)
            return unavailable("PROFILE_COORDINATES_INVALID")
        if (!Number.isFinite(p[altitudeField])
                || (candidate && p.terrainFollowingStatus !== "CANDIDATE"))
            return unavailable("PROFILE_HEIGHT_INVALID")
        points.push([p.longitudeDeg,p.latitudeDeg,p[altitudeField]])
    }
    if (profile.transit) {
        function xyz(p) { return [p.longitudeDeg,p.latitudeDeg,p.elevationM] }
        var out=toArray(profile.transit.departure.points), back=toArray(profile.transit.recovery.points)
        if (!out || !back || out.length+back.length+points.length-2>100000)
            return unavailable("PROFILE_SAMPLES_INVALID")
        points=out.slice(0,-1).map(xyz).concat(points,back.slice(1).map(xyz))
    }
    return {version:String(route.routeVersion),key:key,
            mode:candidate?"FOLLOWING_CANDIDATE":"ORIGINAL_PREVIEW",points:points,reason:"OK"}
}

// This is a local visualization eligibility check, NOT READY/RELEASED,
// simulator admission, a package, or an execution command.
function localPreviewState(route, performance, schedule, terrainSnapshotId, terrainCurrent, terrainDiagnostic) {
    if (!performanceMatchesRoute(route,performance) || !schedule
            || !Number.isFinite(schedule.durationS) || Math.abs(schedule.durationS-performance.durationS)>1e-6)
        return {available:false,reason:"ОЖИДАНИЕ РАСЧЁТА",issues:["ОЖИДАНИЕ РАСЧЁТА"]}
    // The first blocking reason and eligibility are unchanged. Expose the
    // additional known blockers so WARNING and START use the same assessment.
    var issues = []
    function add(reason) { if (issues.indexOf(reason)<0) issues.push(reason) }
    if (!terrainCurrent || !performance.terrainCapUsed || !terrainSnapshotId)
        add(localPreviewTerrainReason(terrainDiagnostic))
    if (terrainDiagnostic && terrainDiagnostic.transitRequired && !performance.transit)
        add(terrainDiagnostic.transitReason || "ОЖИДАНИЕ ВЫЛЕТА И ВОЗВРАТА")
    if (!schedule.insideWindow)
        add("РАСЧЁТНОЕ ВРЕМЯ ВНЕ ОКНА")
    if (!Number.isFinite(performance.remainingPercent) || performance.remainingPercent <= 0
            || !Number.isFinite(performance.requiredPercent) || performance.requiredPercent >= 100)
        add("НЕДОСТАТОЧНО ЭНЕРГИИ")
    var limit = route.terrainFollowing ? Number(route.terrainFollowing.maxDurationS) : NaN
    if (!Number.isFinite(limit) || limit <= 0 || performance.durationS > limit)
        add("ПРЕВЫШЕН ЛИМИТ ВРЕМЕНИ")
    if (issues.length) return {available:false,reason:issues[0],issues:issues}
    return {available:true,reason:"ГОТОВ К ВИЗУАЛЬНОМУ ПРОИГРЫВАНИЮ",issues:[],
            key:JSON.stringify([performance.missionId,performance.routeId,performance.routeVersion,
                performance.inputVersion,terrainSnapshotId,schedule.startMs,schedule.etaMs,
                performance.durationS,performance.requiredPercent,performance.transit ? performance.transit.key : ""])}
}
function localPreviewPosition(route, performance, seconds) {
    if (!performanceMatchesRoute(route,performance) || !Number.isFinite(seconds) || performance.rows.length<2
            || !Number.isFinite(performance.durationS) || performance.durationS<=0) return null
    var elapsed = Math.max(0,Math.min(performance.durationS,seconds))
    var rows = performance.rows, points = route.waypoints
    if (performance.transit && elapsed<rows[0].elapsedS) return transitPosition(route,performance,elapsed,false)
    if (performance.transit && elapsed>rows[rows.length-1].elapsedS) return transitPosition(route,performance,elapsed,true)
    var lo=0, hi=rows.length-1
    while (hi-lo>1) {
        var mid=Math.floor((lo+hi)/2)
        if (rows[mid].elapsedS<=elapsed) lo=mid
        else hi=mid
    }
    var a=rows[lo], b=rows[hi], span=b.elapsedS-a.elapsedS
    if (!(span>0) || String(a.waypointId)!==String(points[lo].waypointId)
            || String(b.waypointId)!==String(points[hi].waypointId)) return null
    var t=Math.max(0,Math.min(1,(elapsed-a.elapsedS)/span))
    var position=t===0 ? points[lo] : t===1 ? points[hi] : interpolate(points[lo],points[hi],t)
    if (!position || !Number.isFinite(Number(position.longitudeDeg)) || !Number.isFinite(Number(position.latitudeDeg)))
        return null
    var dist=a.distanceM+t*(b.distanceM-a.distanceM)
    var heading = t < 1 ? bearing(position,points[hi]) : bearing(points[lo],points[hi])
    if (!Number.isFinite(heading)) heading = bearing(points[lo],points[hi])
    return {routeVersion:String(route.routeVersion),routeId:String(route.routeId),
            inputVersion:String(route.calculationInputVersion),missionId:String(route.missionId),
            speedMps:b.speedMps,headingDeg:heading,waypointId:String(b.waypointId),waypointNumber:hi+1,
            latitudeDeg:Number(position.latitudeDeg),
            longitudeDeg:Number(position.longitudeDeg),distanceM:dist,elapsedS:elapsed,
            progress:dist/performance.distanceM,
            altitudeM:Number(points[lo].altitudeM)+t*(Number(points[hi].altitudeM)-Number(points[lo].altitudeM)),
            remainingPercent:Math.max(0,a.remainingPercent+t*(b.remainingPercent-a.remainingPercent))}
}


// Header and aircraft card must use the same route identity and playhead.
function replayMatchesRoute(route, performance, position, previewState) {
    return !!position && performanceMatchesRoute(route,performance)
        && String(position.routeVersion)===String(route.routeVersion)
        && String(position.routeId)===String(route.routeId)
        && String(position.inputVersion)===String(route.calculationInputVersion)
        && String(position.missionId)===String(route.missionId)
        && Number.isFinite(position.elapsedS) && position.elapsedS>=0
        && position.elapsedS<=performance.durationS
        && !!previewState && previewState.available===true
}

// Read-only presentation of the current scenario calculation. Local replay
// readiness is explicitly separate from canonical VIRTUAL/PHYSICAL READY.
function virtualHeaderPresentation(route, performance, schedule, departureUtc,
                                   previewState, replayPosition, running, localMode, missionReady) {
    var start = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/.test(String(departureUtc || ""))
        ? Date.parse(departureUtc) : NaN
    var current = performanceMatchesRoute(route,performance)
        && Number.isFinite(performance.durationS) && performance.durationS>0
    var timingCurrent = current && schedule && Number.isFinite(start)
        && schedule.startMs===start && Number.isFinite(schedule.durationS)
        && Math.abs(schedule.durationS-performance.durationS)<=1e-6
        && Number.isFinite(schedule.etaMs)
        && Math.abs(schedule.etaMs-start-performance.durationS*1000)<1
    var eligible = localMode && timingCurrent && previewState && previewState.available===true
    var replay = eligible && replayMatchesRoute(route,performance,replayPosition,previewState)
    var active = replay && running
    var complete = replay && !running && replayPosition.elapsedS>=performance.durationS
    var countdown = active || complete
    var status = !localMode ? (missionReady ? "READY" : "NOT READY")
        : complete ? "COMPLETE" : active ? "RUNNING" : eligible ? "READY" : "NOT READY"
    return {etd:formatUtcClock(start),tot:timingCurrent?schedule.tot:"—",
            eta:timingCurrent?schedule.eta:"—",
            trip:current?formatElapsedHms(countdown
                ? Math.max(0,performance.durationS-replayPosition.elapsedS) : performance.durationS):"—",
            tripLabel:countdown?"REMAIN":"TRIP",
            readinessTitle:localMode?"SIL PREVIEW":"SIL READY",
            readinessText:status,
            readinessTone:active?"active":(status==="READY" || complete)?"ready":"blocked"}
}

// Calculation blockers are live conditions, not dismissible mock telemetry.
function virtualReadinessMessages(previewState, localMode, missionReady, lifecycleStatus) {
    var reasons = []
    if (localMode) {
        if (previewState && !previewState.available)
            reasons = previewState.issues || (previewState.reason ? [previewState.reason] : [])
    } else if (!missionReady) {
        reasons = [String(lifecycleStatus || "BLOCKED")]
    }
    return reasons.map(function(reason) {
        return {id:"SIL-READY-"+reason,kind:"WARNING",title:reason,
                detail:(localMode?"Условие локального визуального проигрывания не выполнено. "
                    :"Регламентная готовность виртуальной миссии не подтверждена. ")+reason,
                action:"",requiresIntervention:false,severity:"warning",persistent:true}
    })
}

// One display-only card for the exact assigned SIL fixture. It neither stores
// nor emits telemetry, commands, actual battery/motor readings or flight evidence.
function virtualAircraftCard(reference, route, performance, timing, replayPosition, running, previewState) {
    if (!reference || !reference.aircraft || !reference.vehicle || !reference.passport
            || reference.aircraft.id !== "SIL-MAVIC-3E"
            || reference.vehicle.vehicleId !== reference.aircraft.id
            || reference.vehicle.recordOrigin !== "SIL_FIXTURE"
            || reference.vehicle.referenceModelId !== reference.aircraft.referenceModelId
            || reference.vehicle.configurationId !== reference.aircraft.configurationId
            || reference.aircraft.recordOrigin !== "SIL_FIXTURE"
            || reference.aircraft.referenceModelId !== "DJI-MAVIC-3E"
            || reference.aircraft.configurationId !== "MAVIC-3E-STANDARD") return null
    var card = Object.assign({},reference.aircraft)
    card.scenario = true
    card.modelName = "Mavic 3E · SIL"
    card.imageSource = "assets/uav_multirotor.svg"
    card.state = "SIL · ОЖИДАНИЕ"
    card.stateTone = "idle"
    card.height = card.speed = card.battery = card.batteryEnd = card.engine = null
    card.missionTotalSeconds = card.missionRemainingSeconds = null
    card.missionStarted = false
    card.heading = card.eta = card.tot = card.trip = card.eet = card.range = card.wp = card.progress = "—"
    card.wind = card.c2 = card.gnss = card.link = card.batteryHealth = card.payload = "—"
    card.camera = "Wide · REF"
    card.telemetry = "SIL · РАСЧЁТ"
    if (!performanceMatchesRoute(route,performance)
            || performance.passportRevision !== String(reference.passport.revision || "")) return card
    var validReplay = replayMatchesRoute(route,performance,replayPosition,previewState)
    var pos = validReplay ? replayPosition : localPreviewPosition(route,performance,0)
    if (!pos) return card
    var complete = validReplay && !running && pos.elapsedS>=performance.durationS
    var active = validReplay && running
    card.state = complete ? "SIL · КОНЕЦ" : active ? "SIL · ХОД" :
        previewState && previewState.available ? "SIL · ПЛАН" : "SIL · БЛОК"
    card.stateTone = complete ? "complete" : active ? "active" :
        previewState && previewState.available ? "planned" : "blocked"
    card.missionStarted = active
    card.missionTotalSeconds = performance.durationS
    card.missionRemainingSeconds = Math.max(0,performance.durationS-pos.elapsedS)
    card.height = Number.isFinite(pos.altitudeM) ? pos.altitudeM : null
    card.speed = !complete && Number.isFinite(pos.speedMps) ? pos.speedMps : null
    card.battery = Number.isFinite(pos.remainingPercent) ? pos.remainingPercent : null
    card.batteryEnd = Number.isFinite(performance.remainingPercent) ? performance.remainingPercent : null
    card.energyDeficit = Number.isFinite(performance.requiredPercent) && performance.requiredPercent>=100
    card.wind = "0 м/с · доп."
    card.heading = !complete && Number.isFinite(pos.headingDeg) ? String(Math.round(pos.headingDeg)%360) : "—"
    card.wp = Number.isFinite(pos.waypointNumber) ? String(pos.waypointNumber)+"/"+String(route.waypoints.length) : (pos.phase || "—")
    card.range = (Math.max(0,performance.distanceM-pos.distanceM)/1000).toFixed(2)+" км"
    card.eet = formatElapsedHms(pos.elapsedS)
    card.trip = formatElapsedHms(performance.durationS)
    card.progress = (Math.max(0,Math.min(1,pos.progress))*100).toFixed(1)+"%"
    if (timing && Math.abs(Number(timing.durationS)-performance.durationS)<1e-6) {
        card.eta = timing.eta
        card.tot = timing.tot
    }
    return card
}
