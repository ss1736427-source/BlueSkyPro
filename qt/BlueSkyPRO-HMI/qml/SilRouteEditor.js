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
