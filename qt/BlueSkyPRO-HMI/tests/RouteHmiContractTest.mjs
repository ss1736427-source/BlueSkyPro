// Exercise the same pure screen-space functions embedded in the production QML.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
const qml=fs.readFileSync(new URL('../qml/MapTilerWebMap.qml',import.meta.url),'utf8');

// The embedded map uses its own genuine product token while preserving Chromium's UA.
const uaDefinition=qml.match(/^    function mapClientUserAgent\(baseUserAgent\) \{[\s\S]*?^    \}/m);
assert.ok(uaDefinition);
const uaContext=vm.createContext({});
vm.runInContext(uaDefinition[0],uaContext);
const browserUa='Mozilla/5.0 Chromium/123.0';
const mapAgent=uaContext.mapClientUserAgent(browserUa);
assert.equal(mapAgent,browserUa+' BlueSkyPRO-MAP/1.0');
assert.equal(uaContext.mapClientUserAgent(mapAgent),mapAgent);
assert.equal(uaContext.mapClientUserAgent(''),'BlueSkyPRO-MAP/1.0');
const nativePolicy=fs.readFileSync(new URL('../src/TerrainDownloadPolicy.h',import.meta.url),'utf8');
const nativeAgent=nativePolicy.match(/terrainNativeUserAgent\s*=\s*"([^"]+)"/)?.[1];
assert.ok(nativeAgent);
assert.ok(nativeAgent.includes('BlueSkyPRO-') && mapAgent.includes('BlueSkyPRO-'));
const mapProfileBinding='httpUserAgent: root.mapClientUserAgent(WebEngine.defaultProfile.httpUserAgent)';
assert.ok(qml.includes('profile: mapWebProfile'));
assert.ok(qml.indexOf(mapProfileBinding)>=0 && qml.indexOf(mapProfileBinding)<qml.indexOf('WebEngineView {'));
assert.ok(!qml.includes('mapWebProfile.httpUserAgent ='));
assert.ok(qml.includes('BLUESKY_MAP_UA_PROFILE_MATCH=') && qml.includes('BLUESKY_MAP_UA_PAGE_MATCH='));
console.log('MapTiler shared-key client User-Agent contract PASS');

// The same startup context credential reaches both the map and the native DEM.
const startupSource=fs.readFileSync(new URL('../src/main.cpp',import.meta.url),'utf8');
const integrationQml=fs.readFileSync(new URL('../qml/IntegrationConsole.qml',import.meta.url),'utf8');
const mapChartQml=fs.readFileSync(new URL('../qml/FlightChart.ui.qml',import.meta.url),'utf8');
const unifiedMainQml=fs.readFileSync(new URL('../qml/MainContent.qml',import.meta.url),'utf8');
const vaultSource=fs.readFileSync(new URL('../src/CredentialVault.cpp',import.meta.url),'utf8');
assert.ok(startupSource.includes('qEnvironmentVariable("BLUESKY_MAPTILER_API_KEY").trimmed()'));
assert.ok(startupSource.includes('credentialVault.readSecret(QStringLiteral("maptiler")).trimmed()'));
assert.ok(startupSource.includes('setContextProperty(QStringLiteral("mapTilerApiKey"), mapTilerApiKey)'));
assert.doesNotMatch(startupSource,/BLUESKY_MAPTILER_DEM_API_KEY|maptiler_dem|terrainNativeApiKey/);
assert.doesNotMatch(vaultSource,/maptiler_dem/);
assert.ok(mapChartQml.includes('apiKey: typeof mapTilerApiKey !== "undefined" ? mapTilerApiKey : ""'));
assert.ok(unifiedMainQml.includes('terrainApiKey: typeof mapTilerApiKey !== "undefined" ? mapTilerApiKey : ""'));
assert.equal((integrationQml.match(/text: root\.mapTilerApiKey\b/g)||[]).length,1);
assert.doesNotMatch(integrationQml,/mapTilerDem|maptiler_dem|BLUESKY_MAPTILER_DEM_API_KEY/);
console.log('Unified MapTiler credential / one ADMIN field / native and web bindings PASS');


const definitions=qml.split('\n').filter(line=>/^\s*"function (routeScreenPoints|nearestRoutePoint|routeProgressFractions|routeContrastStops|routeToneForLuminance)\(/.test(line)).map(line=>JSON.parse(line.trim().replace(/,$/,'')));
assert.equal(definitions.length,5);
const context=vm.createContext({});
vm.runInContext(definitions.join('\n'),context);
const f=(x,y,kind='waypoint',selected=false)=>({geometry:{type:'Point',coordinates:[x,y]}, properties:{kind,selected}});
const project=([x,y])=>({x,y});
const a=f(0,0), b=f(12,0), dense=f(2,0), selected=f(3,0,'waypoint',true);
assert.equal(context.nearestRoutePoint([a,b],project,0,0,8),a);
assert.equal(context.nearestRoutePoint([a,b],project,12,0,22),b);
assert.equal(context.nearestRoutePoint([a,b],project,6,0,22),null);
assert.equal(context.nearestRoutePoint([a,b],project,40,0,22),null);
assert.equal(context.nearestRoutePoint([a,f(0,0)],project,0,0,22),null);
assert.equal(context.routeScreenPoints([a,dense,b],project).length,2);
assert.equal(context.routeScreenPoints([a,dense,b,selected],project)[0],selected);
assert.equal(context.routeScreenPoints([a,dense,b],([x,y])=>({x:x*10,y:y*10})).length,3);
assert.ok(Math.abs(context.routeProgressFractions([[7,46],[7.01,46],[7.02,46]])[1]-0.5)<1e-9);
assert.equal(context.routeToneForLuminance(0.2),'#6CDDD9');
assert.equal(context.routeToneForLuminance(0.9),'#117781');
assert.notEqual(context.routeToneForLuminance(0.5),'#6CDDD9');
assert.deepEqual(Array.from(context.routeContrastStops([{progress:0,color:'#6CDDD9'},{progress:0.5,color:null},{progress:1,color:'#117781'}],'#6CDDD9')),[0,'#6CDDD9',0.5,'#6CDDD9',1,'#117781']);
console.log('route HMI screen-space and contrast contracts PASS');

// Regression #1686: QML-style indexed lists must not be rejected by the SIL bridge.
const editor=vm.createContext({});
vm.runInContext(fs.readFileSync(new URL('../qml/SilRouteEditor.js',import.meta.url),'utf8'),editor);
vm.runInContext(`
const a={waypointId:'A',latitudeDeg:46,longitudeDeg:7,altitudeM:50,mandatory:true};
const b={waypointId:'B',latitudeDeg:46.001,longitudeDeg:7,altitudeM:50};
const c={waypointId:'C',latitudeDeg:46.002,longitudeDeg:7,altitudeM:50,mandatory:true};
const base={generatorId:'MT01-SIL-PREVIEW',routeId:'r',routeVersion:'v1',
 calculationInputVersion:'i1',missionId:'m',missionVersion:'1',
 constraints:{minimumAltitudeM:20,maximumAltitudeM:100},
 waypoints:{0:a,1:b,2:c,length:3},segments:{0:{nominalSpeedMps:8},1:{nominalSpeedMps:7},length:2}};
function check(x){if(!x)throw Error('1686 regression');}
const normalized=normalizeRoute(base);
check(Array.isArray(normalized.waypoints) && normalized.waypoints.length===3);
check(Array.isArray(normalized.segments) && normalized.segments.length===2);
check(normalized.missionId===base.missionId && normalized.routeVersion===base.routeVersion);
check(toArray({length:2,0:a})===null && toArray({length:200001})===null);
const draft=edit(base,{kind:'position',id:'B',latitude:46.001,longitude:7.001},1);
check(draft && draft.route.trajectoryGeometryComplete===false && draft.route.manualDraft);
check(base.waypoints[1].longitudeDeg===7 && draft.route.waypoints[1].longitudeDeg===7.001);
check(Math.abs(bearing(a,b))<1e-6 && Math.abs(bearing(b,a)-180)<1e-6);
const origin={longitudeDeg:7,latitudeDeg:45.999,originKind:'PLANNED_TAKEOFF',coordinateReferenceSystem:'EPSG:4326'};
const transit=transitSketch(normalized,JSON.stringify({origin}));
check(transit.departureM>100 && transit.returnM>300 && transit.evidenceClass==='UNVALIDATED_RETURN_TO_TAKEOFF_ASSUMPTION');
check(normalized.waypoints.length===3 && normalized.segments.length===2);
check(transitSketch(normalized,'{}')===null);
`,editor);
assert.ok(qml.includes("l.id.startsWith('bluesky-')") && qml.includes("if(old!==routePointDisplayKey)source.setData(data)"));
console.log('1686 indexed route, geometry-preserving transit and display contracts PASS');

 // Elevated route display uses completed VISUAL_ONLY samples, including a
 // rejected plan's original profile; nothing here changes admission.
 vm.runInContext(`
 const sid='MAPTILER-VISUAL-SHA256:test';
 const profile={status:'READY_VISUAL_ONLY',missionId:'m',routeId:'r',routeVersion:'v1',inputVersion:'i1',
   snapshotId:sid,followingStatus:'DURATION_CONFLICT',samples:[
    {longitudeDeg:7,latitudeDeg:46,elevationM:1000,visualTrajectoryElevationM:1094,evidenceClass:'VISUAL_ONLY',snapshotId:sid},
    {longitudeDeg:7,latitudeDeg:46.001,elevationM:1120,visualTrajectoryElevationM:1214,evidenceClass:'VISUAL_ONLY',snapshotId:sid}]};
 const visualOriginal=visualRouteElevationPayload(normalized,profile);
 check(visualOriginal.mode==='ORIGINAL_PREVIEW' && visualOriginal.points.length===2);
 check(visualOriginal.points[0][2]===1094 && visualOriginal.points[1][2]===1214);
 check(visualOriginal.key===elevationRevisionKey(normalized));
 const candidateProfile={...profile,followingStatus:'CANDIDATE',samples:profile.samples.map((p,i)=>({...p,
  terrainFollowingStatus:'CANDIDATE',followingElevationM:1100+i*125}))};
 const elevatedCandidate=visualRouteElevationPayload(normalized,candidateProfile);
 check(elevatedCandidate.mode==='FOLLOWING_CANDIDATE' && elevatedCandidate.points[1][2]===1225);
 check(visualRouteElevationPayload(normalized,{...profile,inputVersion:'stale'}).reason==='PROFILE_REVISION_MISMATCH');
 check(!visualRouteElevationPayload({...normalized,missionId:'m2'},profile).points.length);
 check(visualRouteElevationPayload(normalized,{...profile,status:'ACQUIRING_VISUAL_TERRAIN'}).reason==='PROFILE_NOT_READY');
 check(!visualRouteElevationPayload(normalized,{...profile,samples:[profile.samples[0],{...profile.samples[1],snapshotId:'wrong'}]}).points.length);
 check(!visualRouteElevationPayload(normalized,{...candidateProfile,samples:profile.samples}).points.length);
 check(visualRouteElevationPayload(normalized,{...profile,samples:profile.samples.map(p=>({...p,visualTrajectoryElevationM:null}))}).reason==='PROFILE_HEIGHT_INVALID');
 check(!visualRouteElevationPayload({...normalized,generatorId:'PHYSICAL'},profile).points.length);
 check(normalized.waypoints[0].altitudeM===50 && normalized.routeVersion==='v1');
 `,editor);
 const {routeElevationMesh,routeElevationMatrix}=await import('../qml/RouteElevation.mjs');
 const calls=[];
 const mercator={fromLngLat([lon,lat],z){calls.push(z);return {x:(lon+180)/360,y:(90-lat)/180,z:z/30000000};}};
 const points=[[7,46,1000],[7.001,46,1094]];
 const mesh=routeElevationMesh(points,mercator);
 assert.deepEqual(calls,[1000,1094]);
 assert.ok(Math.abs(mesh.vertices[2]-1000/30000000)<1e-10);
 assert.ok(Math.abs(mesh.vertices[5]-1094/30000000)<1e-10);
 assert.ok(mesh.vertices[5]>mesh.vertices[2]);
 const matrix=routeElevationMatrix([1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1],mesh.origin,mesh.origin.x);
 assert.equal(matrix[0],1); assert.equal(matrix[10],1);
 assert.ok(Math.abs(matrix[12]-mesh.origin.x)<1e-7);
 assert.ok(qml.includes('args.defaultProjectionData&&args.defaultProjectionData.mainMatrix'));
 assert.ok(qml.includes('routeKeyForElevation&&elevatedRouteKey===routeKeyForElevation'));
 // Exercise the real map layer functions without loading a remote basemap.
 const elevationLines=qml.split('\n');
 const elevationStart=elevationLines.findIndex(l=>l.includes('"let elevatedRoute=[]'));
 const elevationEnd=elevationLines.findIndex(l=>l.includes('"let localReplayMarker=') && elevationLines.indexOf(l)>elevationStart);
 assert.ok(elevationStart>=0 && elevationEnd>elevationStart);
 const elevationFns=elevationLines.slice(elevationStart,elevationEnd).concat(
  elevationLines.filter(l=>l.includes('"window.blueskySetRouteElevation=function')))
  .map(l=>JSON.parse(l.trim().replace(/,$/,'')));
 // Model separate MapLibre style-JSON and tile/source readiness. The old
 // isStyleLoaded-only path stranded the layer if the DEM result arrived in
 // the middle of a setData or tile request and no new route was submitted.
 const mapElevationContext=vm.createContext({});
 vm.runInContext(`
 let terrainOn=true,routeDrag=null,routeTone='#6CDDD9',called=0,layer=null;
 let styleCreated=false,allSourcesReady=false,layerCreates=0,projectionType='mercator',failInit=false,failDraw=false;
 let routeData={features:[{properties:{kind:'route'}}]};
 const element={hidden:true,textContent:'',title:''},paint={'bluesky-route-line':{'line-opacity':1},'bluesky-route-direction':{'icon-opacity':1}};
 const raf=[],handlers={};const requestAnimationFrame=f=>raf.push(f);
 function flush(){while(raf.length)raf.shift()();}
 function emit(name){for(const f of handlers[name]||[])f();}
 const window={},document={getElementById:()=>element},console={warn(){}};
 const maplibregl={MercatorCoordinate:{}};
 const routeElevationRenderer=()=>{if(failInit)throw Error('GPU');return {draw(){called++;return !failDraw},dispose(){}}};
 const map={getTerrain:()=>terrainOn?{}:null,getProjection:()=>({type:projectionType}),
  getCenter:()=>({lng:7}),isStyleLoaded:()=>allSourcesReady,
  on(name,f){(handlers[name]||=[]).push(f)},
  getLayer(id){return id==='bluesky-route-elevated'?layer:paint[id]},
  addLayer(l){if(!styleCreated)throw Error('Style is not done loading');if(layer)throw Error('duplicate layer');layer=l;layerCreates++;l.onAdd(map,{})},triggerRepaint(){},
  getPaintProperty(id,p){return paint[id][p]},setPaintProperty(id,p,v){paint[id][p]=v}};
 const check=(x,message)=>{if(!x)throw Error(message||'3D elevation presentation regression')};
 `+elevationFns.join('\n')+`
 const payload={version:'v1',key:'m/r/v1/i1',mode:'ORIGINAL_PREVIEW',points:[[7,46,1094],[7.01,46,1214]],reason:'OK'};
 const frame={defaultProjectionData:{mainMatrix:Array(16).fill(1)}};
 routeVersionForElevation='v1';routeKeyForElevation=payload.key;
 // DEM arrives BEFORE the initial style load, then source tiles keep loading.
 window.blueskySetRouteElevation(payload);flush();
 check(layer===null && element.title.startsWith('WAIT_STYLE'),'pending style must be explicit');
 styleCreated=true;emit('style.load');flush();
 check(layer!==null && !allSourcesReady && layerCreates===1,'create 3D layer on style.load without waiting for tiles');
 check(paint['bluesky-route-line']['line-opacity']===1 && element.title.startsWith('WAIT_DRAW'));
 layer.render({},frame);flush();
 check(called===1 && paint['bluesky-route-line']['line-opacity']===0.22 && element.textContent.includes('НЕ ДОПУСК'));
 // Tile loads and idle must not re-add an existing layer.
 allSourcesReady=true;emit('load');emit('idle');flush();check(layerCreates===1);
 routeKeyForElevation='m/r/v1/stale';layer.render({},frame);flush();
 check(called===1 && paint['bluesky-route-line']['line-opacity']===1 && element.title.startsWith('REVISION_MISMATCH'));
 routeKeyForElevation=payload.key;layer.render({},frame);flush();
 routeDrag={snapped:false};layer.render({},frame);flush();check(element.title.startsWith('EDITING'));
 routeDrag=null;layer.render({},frame);flush();
 terrainOn=false;layer.render({},frame);flush();
 check(element.hidden && paint['bluesky-route-line']['line-opacity']===1);
 terrainOn=true;
 // DEM result AFTER style.load when GeoJSON setData / tiles are loading.
 layer.onRemove();layer=null;styleCreated=false;allSourcesReady=false;
 window.blueskySetRouteElevation({reason:'PROFILE_NOT_READY'});flush();
 styleCreated=true;emit('style.load');check(layer===null);
 window.blueskySetRouteElevation(payload);flush();
 check(layerCreates===2 && !allSourcesReady,'payload must create layer with sources busy after style.load');
 layer.render({},frame);flush();check(element.title.startsWith('DRAWN'));
 // Full style reload, including recovery from a missed style.load event at idle.
 layer.onRemove();layer=null;styleCreated=false;allSourcesReady=false;
 window.blueskySetRouteElevation(payload);flush();check(layer===null);
 styleCreated=true;allSourcesReady=true;emit('idle');flush();check(layerCreates===3);
 layer.render({},{});flush();check(element.title.startsWith('MATRIX_INVALID'));
 projectionType='globe';layer.render({},frame);flush();check(element.title.startsWith('PROJECTION_UNSUPPORTED'));
 projectionType='mercator';failDraw=true;layer.render({},frame);flush();
 check(element.title.startsWith('DRAW_FAILED') && paint['bluesky-route-line']['line-opacity']===1);
 failDraw=false;layer.render({},frame);flush();check(element.title.startsWith('DRAWN'));
 window.blueskySetRouteElevation({reason:'PROFILE_HEIGHT_INVALID'});flush();
 check(element.title.startsWith('PROFILE_HEIGHT_INVALID'));
 // A failed WebGL initialization stays an explicit failure, never false DRAWN.
 layer.onRemove();layer=null;failInit=true;window.blueskySetRouteElevation(payload);flush();emit('idle');flush();
 check(element.title.startsWith('GPU_INIT_FAILED') && paint['bluesky-route-line']['line-opacity']===1);
 `,mapElevationContext);
 assert.equal((qml.match(/resetRouteElevationStyle\(\);map\.setStyle\(/g)||[]).length,
              (qml.match(/map\.setStyle\(/g)||[]).length);
 console.log('3D route elevation / style vs source readiness / idle recovery / exact diagnostics / isolation PASS');


// Reference-only V-FLT performance: per-leg speed, time and energy.
vm.runInContext(`
const reference = {vehicle:{vehicleId:'SIL-MAVIC-3E',recordOrigin:'SIL_FIXTURE',
 referenceModelId:'DJI-MAVIC-3E',configurationId:'MAVIC-3E-STANDARD'},
 passport:{batteryEnergyWh:77,referenceFlightTimeMin:45,maximumHorizontalSpeedMps:15,
 revision:'MAVIC-3E-STANDARD-PASSPORT-002',sourceReference:'reference'}};
const perfRoute={...normalized,segments:[
 {fromWaypointId:'A',toWaypointId:'B',nominalSpeedMps:5},
 {fromWaypointId:'B',toWaypointId:'C',nominalSpeedMps:2.5}]};
const perf=estimateVirtualRoutePerformance(perfRoute,reference,null);
check(perf && perf.evidenceClass==='DERIVED_SCENARIO' && perf.windAssumption==='ZERO_WIND');
check(perf.rows[0].elapsedS===0 && perf.rows[0].remainingPercent===100);
check(perf.rows[1].speedMps===5 && perf.rows[2].speedMps===2.5);
check(Math.abs(perf.durationS - (distance(a,b)/5+distance(b,c)/2.5))<1e-9);
check(Math.abs(perf.powerW - 77/0.75)<1e-9);
check(Math.abs(perf.remainingPercent - 100*(1-perf.durationS/2700))<1e-9);
const capped=estimateVirtualRoutePerformance(perfRoute,reference,2);
check(capped.terrainCapUsed && capped.durationS>perf.durationS && capped.remainingPercent<perf.remainingPercent);
check(capped.rows[1].speedMps===2 && capped.rows[2].speedMps===2);
const longRoute={...perfRoute,waypoints:[a,{...b,latitudeDeg:46.2},{...c,latitudeDeg:46.3}]};
const long=estimateVirtualRoutePerformance(longRoute,reference,null);
check(long.requiredPercent>100 && long.remainingPercent===0);
check(!estimateVirtualRoutePerformance({...perfRoute,generatorId:'PHYSICAL'},reference,null));
check(!estimateVirtualRoutePerformance(perfRoute,{...reference,vehicle:{...reference.vehicle,recordOrigin:'PHYSICAL_LIVE'}},null));
check(!estimateVirtualRoutePerformance({...perfRoute,segments:[{fromWaypointId:'B',toWaypointId:'A',nominalSpeedMps:5},perfRoute.segments[1]]},reference,null));
check(!estimateVirtualRoutePerformance({...perfRoute,segments:[{...perfRoute.segments[0],nominalSpeedMps:0},perfRoute.segments[1]]},reference,null));
check(perfRoute.waypoints[1].longitudeDeg===7 && perfRoute.routeVersion==='v1');
`,editor);
console.log('V-FLT reference performance / terrain cap / depletion / isolation PASS');

// Execute the actual map drag finalization functions with a fake bridge.
// The restoration must not emit any edit or change the original route revision.
const dragFns=qml.split('\n').filter(l=>/^\s*"function (routeReturnToOrigin|restoreDraggedRoute|finishRouteDrag)\(/.test(l)).map(l=>JSON.parse(l.trim().replace(/,$/,'')));
assert.equal(dragFns.length,3);
const dragCtx=vm.createContext({});
vm.runInContext(dragFns.join('\n')+`
let routeInputSignature='v1', routeDrag=null, routeData=null, edits=[], selections=[], redraws=0;
const map={dragPan:{enable(){}},getCanvas(){return {style:{}}},triggerRepaint(){}};
const routeControllerBridge={requestWaypointSelection(...args){selections.push(args)},
 requestPreviewPosition(...args){edits.push(args)},editWaypointPosition(...args){edits.push(args)}};
function applyRoute(){redraws++;}
function prepare(touch=false,preview=true){
 const originalData={features:[{geometry:{coordinates:[7,46]}},{properties:{kind:'intersection'}}]};
 routeData={features:[{geometry:{coordinates:[7.01,46]}}]};
 routeDrag={id:'B',version:'v1',preview,editable:true,signature:'v1',
 original:[7,46],current:[7.01,46],originalData,start:[100,100],touch,
 panWasEnabled:true,snapped:false,moved:true};
}
function check(value){if(!value)throw Error('route snap regression');}
check(routeReturnToOrigin([100,100],106,100,false));
check(!routeReturnToOrigin([100,100],107,100,false));
check(routeReturnToOrigin([100,100],112,100,true));
check(!routeReturnToOrigin([100,100],113,100,true));
prepare();const rev=routeDrag.version;
restoreDraggedRoute(routeDrag);
check(routeDrag.current[0]===7 && routeData.features[1].properties.kind==='intersection');
finishRouteDrag(false);
check(edits.length===0 && selections.length===1 && routeInputSignature===rev);
prepare();finishRouteDrag(false,{x:105,y:100});
check(edits.length===0 && routeData.features.length===2);
prepare(true);finishRouteDrag(false,{x:112,y:100});
check(edits.length===0);
prepare();finishRouteDrag(true);check(edits.length===0 && routeData.features.length===2);
prepare();finishRouteDrag(false,{x:130,y:100});
check(edits.length===1 && edits[0][0]==='v1' && edits[0][1]==='B' && edits[0][3]===7.01);
prepare(false,false);finishRouteDrag(false,{x:104,y:100});check(edits.length===1);
prepare();routeInputSignature='v2';finishRouteDrag(false,{x:130,y:100});
check(edits.length===1 && routeInputSignature==='v2');
`,dragCtx);
console.log('route snap, cancellation, exact restoration and intentional edit PASS');

// Planned UTC schedule and local visual replay only; no readiness/release seam.
vm.runInContext(`
const scheduled=calculatedSchedule('2026-12-27T23:59:00Z',120,'2026-12-28T01:00:00Z',true);
check(scheduled.etd==='23:59' && scheduled.tot==='23:59' && scheduled.trip==='00:02:00' && scheduled.eta==='00:01 +1' && scheduled.insideWindow);
check(!calculatedSchedule('2026-12-27T10:30:00',120,'2026-12-27T11:30:00Z',true));
check(calculatedSchedule('2026-12-27T10:30:00Z',120,'2026-12-27T10:31:00Z',true).insideWindow===false);
check(calculatedSchedule('2026-12-27T10:30:00Z',120,'2026-12-27T11:30:00Z',false).tot==='—');
const replayRoute={...perfRoute,terrainFollowing:{maxDurationS:2700}};
const replayPerf=estimateVirtualRoutePerformance(replayRoute,reference,2);
const replayTiming=calculatedSchedule('2026-12-27T10:30:00Z',replayPerf.durationS,'2026-12-27T11:30:00Z',true);
const local=localPreviewState(replayRoute,replayPerf,replayTiming,'visual-snapshot-1',true);
check(local.available && local.key);
check(!localPreviewState(replayRoute,replayPerf,replayTiming,'visual-snapshot-1',false).available);
// Missing, failed, obsolete and infeasible terrain remain blocked. Only the
// user-visible reason may differ for a current, completed profile.
const terrainLimit={matchesRoute:true,profileStatus:'READY_VISUAL_ONLY',followingStatus:'DURATION_CONFLICT'};
const blockedTerrain=localPreviewState(replayRoute,replayPerf,replayTiming,'visual-snapshot-1',false,terrainLimit);
check(!blockedTerrain.available && blockedTerrain.reason==='ПРЕВЫШЕН ЛИМИТ ВРЕМЕНИ');
const staleTerrain=localPreviewState(replayRoute,replayPerf,replayTiming,'visual-snapshot-1',false,{...terrainLimit,matchesRoute:false});
check(!staleTerrain.available && staleTerrain.reason==='ОЖИДАНИЕ ПРОФИЛЯ РЕЛЬЕФА');
const fetchingTerrain=localPreviewState(replayRoute,replayPerf,replayTiming,'',false,{...terrainLimit,profileStatus:'ACQUIRING_VISUAL_TERRAIN'});
check(!fetchingTerrain.available && fetchingTerrain.reason==='ОЖИДАНИЕ ПРОФИЛЯ РЕЛЬЕФА');
const failedTerrain=localPreviewState(replayRoute,replayPerf,replayTiming,'',false,{...terrainLimit,profileStatus:'FAILED: TERRAIN_TILE_DECODE_FAILED'});
check(!failedTerrain.available && failedTerrain.reason==='ОШИБКА ПРОФИЛЯ РЕЛЬЕФА');
const speedTerrain=localPreviewState(replayRoute,replayPerf,replayTiming,'visual-snapshot-1',false,{...terrainLimit,followingStatus:'SPEED_CONFLICT'});
check(!speedTerrain.available && speedTerrain.reason==='ЛИМИТ ВЕРТИКАЛЬНОЙ ДИНАМИКИ');
const altitudeTerrain=localPreviewState(replayRoute,replayPerf,replayTiming,'visual-snapshot-1',false,{...terrainLimit,followingStatus:'ALTITUDE_CONFLICT'});
check(!altitudeTerrain.available && altitudeTerrain.reason==='ПРЕВЫШЕН ЛИМИТ ВЫСОТЫ');
const mappingTerrain=localPreviewState(replayRoute,replayPerf,replayTiming,'visual-snapshot-1',false,{...terrainLimit,followingStatus:'MAPPING_ALTITUDE_CONFLICT'});
check(!mappingTerrain.available && mappingTerrain.reason==='ТРЕБУЕТСЯ ПЕРЕРАСЧЁТ GSD');
const missingTerrainCap=localPreviewState(replayRoute,{...replayPerf,terrainCapUsed:false},replayTiming,'visual-snapshot-1',true,{...terrainLimit,followingStatus:'CANDIDATE'});
check(!missingTerrainCap.available && missingTerrainCap.reason==='ОЖИДАНИЕ РАСЧЁТА С РЕЛЬЕФОМ');
check(!localPreviewState(replayRoute,replayPerf,replayTiming,'',true).available);
check(!localPreviewState(replayRoute,{...replayPerf,requiredPercent:100,remainingPercent:0},replayTiming,'visual-snapshot-1',true).available);
check(!localPreviewState(replayRoute,{...replayPerf,evidenceClass:'PHYSICAL_LIVE'},replayTiming,'visual-snapshot-1',true).available);
check(!localPreviewState({...replayRoute,routeVersion:'v2'},replayPerf,replayTiming,'visual-snapshot-1',true).available);
check(!localPreviewState(replayRoute,replayPerf,{...replayTiming,insideWindow:false},'visual-snapshot-1',true).available);
check(!localPreviewState({...replayRoute,terrainFollowing:{maxDurationS:1}},replayPerf,replayTiming,'visual-snapshot-1',true).available);
check(localPreviewState(replayRoute,replayPerf,replayTiming,'visual-snapshot-2',true).key!==local.key);
const replayStart=localPreviewPosition(replayRoute,replayPerf,0);
const replayMid=localPreviewPosition(replayRoute,replayPerf,replayPerf.rows[1].elapsedS/2);
const replayEnd=localPreviewPosition(replayRoute,replayPerf,replayPerf.durationS);
check(replayStart.latitudeDeg===a.latitudeDeg && replayStart.remainingPercent===100);
check(replayMid.latitudeDeg>a.latitudeDeg && replayMid.latitudeDeg<b.latitudeDeg && replayMid.progress>0);
check(replayEnd.latitudeDeg===c.latitudeDeg && Math.abs(replayEnd.progress-1)<1e-8);
check(!localPreviewPosition({...replayRoute,routeVersion:'v2'},replayPerf,1));
`,editor);
const mainQml=fs.readFileSync(new URL('../qml/MainContent.qml',import.meta.url),'utf8');
const rightQml=fs.readFileSync(new URL('../qml/RightPanel.ui.qml',import.meta.url),'utf8');
assert.ok(mainQml.includes('ready: root.missionReady'));
assert.ok(mainQml.includes('missionReleased: root.missionReleased'));
assert.ok(rightQml.includes('else if (root.missionReleased)'));
assert.ok(rightQml.includes('root.virtualPreviewRequested()'));
console.log('UTC timing / local visual preview / revision and flight-release isolation PASS');

// V-FLT header: one readiness assessment, planned UTC values and replay clock.
vm.runInContext(`
const headerDeparture='2026-12-27T10:30:00Z';
function header(p=replayPerf,t=replayTiming,state=local,pos=null,running=false,
                route=replayRoute,departure=headerDeparture,localMode=true,ready=false) {
 return virtualHeaderPresentation(route,p,t,departure,state,pos,running,localMode,ready);
}
const headerMissing=header(null,null,{available:false});
check(headerMissing.etd==='10:30' && headerMissing.tot==='—' && headerMissing.trip==='—'
 && headerMissing.eta==='—' && headerMissing.readinessText==='NOT READY');
check(header(null,null,{available:false},null,false,replayRoute,'local time').etd==='—');
const headerPlanned=header();
check(headerPlanned.readinessTitle==='SIL PREVIEW' && headerPlanned.readinessText==='READY'
 && headerPlanned.readinessTone==='ready' && headerPlanned.tripLabel==='TRIP');
check(headerPlanned.etd===replayTiming.etd && headerPlanned.tot===replayTiming.tot
 && headerPlanned.trip===replayTiming.trip && headerPlanned.eta===replayTiming.eta);
const headerActive=header(replayPerf,replayTiming,local,replayMid,true);
check(headerActive.readinessText==='RUNNING' && headerActive.readinessTone==='active'
 && headerActive.tripLabel==='REMAIN'
 && headerActive.trip===formatElapsedHms(replayPerf.durationS-replayMid.elapsedS));
const headerFinished=header(replayPerf,replayTiming,local,replayEnd);
check(headerFinished.readinessText==='COMPLETE' && headerFinished.trip==='00:00:00'
 && headerFinished.tripLabel==='REMAIN');
const headerStale=header(replayPerf,replayTiming,local,replayMid,true,{...replayRoute,routeVersion:'v2'});
check(headerStale.readinessText==='NOT READY' && headerStale.trip==='—' && headerStale.eta==='—');
const headerStaleReplay=header(replayPerf,replayTiming,local,{...replayMid,inputVersion:'old'},true);
check(headerStaleReplay.readinessText==='READY' && headerStaleReplay.tripLabel==='TRIP');
const headerStaleTime=header(replayPerf,replayTiming,local,replayMid,true,replayRoute,'2026-12-27T10:45:00Z');
check(headerStaleTime.etd==='10:45' && headerStaleTime.eta==='—'
 && headerStaleTime.readinessText==='NOT READY' && headerStaleTime.tripLabel==='TRIP');
const multiple=localPreviewState({...replayRoute,terrainFollowing:{maxDurationS:1}},
 {...replayPerf,requiredPercent:100,remainingPercent:0},{...replayTiming,insideWindow:false},
 '',false,terrainLimit);
check(!multiple.available && multiple.reason==='ПРЕВЫШЕН ЛИМИТ ВРЕМЕНИ' && multiple.issues.length===3);
const actualWarnings=virtualReadinessMessages(multiple,true,false,'BLOCKED');
check(actualWarnings.length===3 && actualWarnings.every(m=>m.persistent && !m.requiresIntervention
 && m.severity==='warning' && m.id.startsWith('SIL-READY-')));
check(header(replayPerf,replayTiming,multiple,replayMid,true).readinessText==='NOT READY');
check(virtualReadinessMessages(local,true,false,'BLOCKED').length===0);
check(virtualReadinessMessages({available:false,reason:''},true,false,'BLOCKED').length===0);
const admitted=header(replayPerf,replayTiming,local,replayMid,true,replayRoute,headerDeparture,false,true);
check(admitted.readinessTitle==='SIL READY' && admitted.readinessText==='READY' && admitted.tripLabel==='TRIP');
check(virtualReadinessMessages(null,false,true,'READY').length===0);
check(virtualReadinessMessages(null,false,false,'BLOCKED').length===1);
`,editor);
const headerQml=fs.readFileSync(new URL('../qml/TopHeader.ui.qml',import.meta.url),'utf8');
assert.ok(mainQml.includes('virtualSystemMessages: root.virtualHeaderMessages'));
assert.ok(mainQml.includes('root.localPreviewState,root.localReplayPosition,root.localPreviewRunning'));
assert.ok(mainQml.includes('onReadinessClicked: root.missionProfileOpen = true'));
assert.ok(mainQml.includes('warningCount: root.systemMessageCount'));
assert.ok(headerQml.includes('title: root.tripLabel') && headerQml.includes('title: root.readinessTitle'));
assert.ok(rightQml.includes('virtualSystemMessages !== null ? virtualSystemMessages : systemMessages'));
assert.ok(rightQml.includes('message.persistent || acknowledgedMessageIds.indexOf(message.id) < 0'));
assert.ok(rightQml.includes('if (!selectedInformationMessage.persistent)'));
console.log('V-FLT header readiness / replay countdown / active warning isolation PASS');


// The UAV card is a read-only projection of the same calculation and playhead.
vm.runInContext(`
const cardRef={...reference,aircraft:{id:'SIL-MAVIC-3E',recordOrigin:'SIL_FIXTURE',
 referenceModelId:'DJI-MAVIC-3E',configurationId:'MAVIC-3E-STANDARD'}};
const waiting=virtualAircraftCard(cardRef,null,null,null,null,false,null);
check(waiting.id==='SIL-MAVIC-3E' && waiting.scenario && waiting.battery===null && waiting.speed===null);
check(waiting.missionRemainingSeconds===null && waiting.stateTone==='idle');
const planned=virtualAircraftCard(cardRef,replayRoute,replayPerf,replayTiming,null,false,local);
check(planned.speed===replayPerf.rows[1].speedMps && planned.height===replayStart.altitudeM);
check(planned.battery===100 && planned.batteryEnd===replayPerf.remainingPercent);
check(planned.missionRemainingSeconds===replayPerf.durationS && planned.stateTone==='planned');
check(planned.tot===replayTiming.tot && planned.eta===replayTiming.eta);
const active=virtualAircraftCard(cardRef,replayRoute,replayPerf,replayTiming,replayMid,true,local);
check(active.battery===replayMid.remainingPercent && active.height===replayMid.altitudeM);
check(active.stateTone==='active' && active.missionStarted && active.missionRemainingSeconds<planned.missionRemainingSeconds);
check(active.heading===String(Math.round(replayMid.headingDeg)%360) && active.wp==='2/3');
check(active.speed===replayMid.speedMps && active.eet===formatElapsedHms(replayMid.elapsedS));
check(active.engine===null && active.c2==='—' && active.gnss==='—' && active.link==='—');
const finished=virtualAircraftCard(cardRef,replayRoute,replayPerf,replayTiming,replayEnd,false,local);
check(finished.missionRemainingSeconds===0 && finished.stateTone==='complete' && finished.progress==='100.0%');
check(finished.speed===null && finished.heading==='—' && finished.range==='0.00 км');
check(finished.battery===replayPerf.remainingPercent && !finished.missionStarted);
const stale=virtualAircraftCard(cardRef,replayRoute,replayPerf,replayTiming,{...replayMid,routeVersion:'v0'},true,local);
check(stale.stateTone==='planned' && stale.battery===100 && !stale.missionStarted);
const staleInput=virtualAircraftCard(cardRef,{...replayRoute,calculationInputVersion:'v99'},replayPerf,replayTiming,replayMid,true,local);
check(staleInput.stateTone==='idle' && staleInput.battery===null);
const stalePassport=virtualAircraftCard({...cardRef,passport:{...cardRef.passport,revision:'new'}},replayRoute,replayPerf,replayTiming,replayMid,true,local);
check(stalePassport.stateTone==='idle' && stalePassport.battery===null);
const blocked=virtualAircraftCard(cardRef,replayRoute,replayPerf,replayTiming,replayMid,true,{available:false});
check(blocked.stateTone==='blocked' && blocked.battery===100 && !blocked.missionStarted);
const depleted=virtualAircraftCard(cardRef,replayRoute,{...replayPerf,requiredPercent:105,remainingPercent:0},replayTiming,null,false,{available:false});
check(depleted.energyDeficit && depleted.batteryEnd===0 && depleted.stateTone==='blocked');
check(virtualAircraftCard({...cardRef,aircraft:{...cardRef.aircraft,id:'BS-001'}},replayRoute,replayPerf,replayTiming,null,false,local)===null);
check(virtualAircraftCard({...cardRef,vehicle:{...cardRef.vehicle,recordOrigin:'PHYSICAL_LIVE'}},replayRoute,replayPerf,replayTiming,null,false,local)===null);
check(cardRef.aircraft.battery===undefined && replayRoute.waypoints[1].altitudeM===b.altitudeM);
`,editor);
const fleetQml=fs.readFileSync(new URL('../qml/UAVFleetPanel.qml',import.meta.url),'utf8');
const fleetForm=fs.readFileSync(new URL('../qml/UAVFleetPanelForm.ui.qml',import.meta.url),'utf8');
assert.ok(mainQml.includes('virtualCard: root.virtualUavCard'));
assert.ok(mainQml.includes('onDecisionRequested: if (!root.virtualExecutionEnabled)'));
assert.ok(fleetQml.includes('running: !root.virtualMode && root.uavModel.some'));
assert.ok(fleetQml.includes('root.virtualCard ? root.virtualCardSlot : []'));
assert.ok(fleetForm.includes('root.virtualDisplayCard || modelData'));
console.log('SIL UAV card assignment / live calculation / completion / stale and physical isolation PASS');

// Full preview with native-shaped, visual-only connectors. Work XY stays intact.
vm.runInContext(`
{
 const route={...replayRoute,constraints:{minimumClearanceM:20,maximumAltitudeM:150},
    terrainFollowing:{policyId:'MAVIC-3E-SIL-TERRAIN-1',evidenceClass:'DERIVED_SCENARIO',
      maxSpeedMps:15,minSpeedMps:1,maxClimbMps:3,maxDescentMps:3,maxVerticalAccelerationMps2:1,maxDurationS:2700}};
 const before=JSON.stringify(route);
 const visual={...candidateProfile,samples:[a,b,c].map(w=>({...w,snapshotId:sid,evidenceClass:'VISUAL_ONLY',
            elevationM:100,followingElevationM:150,terrainFollowingStatus:'CANDIDATE'}))};
 const following={status:'CANDIDATE',speedMps:2};
 const input=transitRequest(route,transit,reference,visual,following);
 check(input && input.speed===2 && input.padLat===origin.latitudeDeg);
 check(!transitRequest({...route,generatorId:'PHYSICAL'},transit,reference,visual,following));
 check(!transitRequest(route,transit,reference,{...visual,routeVersion:'old'},following));
 const point=(w,z,x,t)=>({longitudeDeg:w.longitudeDeg,latitudeDeg:w.latitudeDeg,groundM:100,
                      elevationM:z,distanceM:x,elapsedS:t});
 const result={status:'CANDIDATE',key:input.key,evidenceClass:'VISUAL_ONLY',
    departure:{durationS:85,distanceM:110,transitionAglM:70,points:[point(origin,100,0,0),
       point(origin,170,0,20),point(a,170,110,75),point(a,150,110,85)]},
    recovery:{durationS:185,distanceM:330,transitionAglM:50,points:[
       point(c,150,0,0),point(origin,150,330,165),point(origin,100,330,185)]}};
 const shifted=transitRequest(route,{...transit,origin:[7.001,origin.latitudeDeg]},reference,visual,following);
 check(!currentTransit(shifted,result));
 check(!currentTransit(input,{...result,status:'OUT_PAD_BLOCKED'}));
 check(!currentTransit(input,{...result,departure:{...result.departure,durationS:0}}));
 const plan=currentTransit(input,result);
 check(plan);
 const full=estimateVirtualRoutePerformance(route,reference,2,plan);
 check(Math.abs(full.durationS-replayPerf.durationS-270)<1e-6 && full.rows[0].elapsedS===85);
 check(full.rows[0].distanceM===110 && Math.abs(full.distanceM-replayPerf.distanceM-440)<1e-6);
 check(full.consumptionWh>replayPerf.consumptionWh && full.remainingPercent<full.rows[2].remainingPercent);
 const launch=localPreviewPosition(route,full,10);
 const land=localPreviewPosition(route,full,full.durationS);
 check(launch.altitudeM===35 && launch.speedMps===0 && launch.latitudeDeg===origin.latitudeDeg);
 check(land.altitudeM===0 && land.progress===1 && land.latitudeDeg===origin.latitudeDeg);
 const xyz=visualRouteElevationPayload(route,{...visual,transit:plan}).points;
 check(xyz.length===8 && xyz[0][2]===100 && xyz[1][2]===170 && xyz[7][2]===100);
 check(JSON.stringify(route)===before);
 const diag={transitRequired:true,transitReason:'PAD_BLOCKED'};
 check(!localPreviewState(route,replayPerf,replayTiming,sid,true,diag).available);
 const timing=calculatedSchedule('2026-12-27T10:30:00Z',full.durationS,'2026-12-27T11:30:00Z',true);
 check(localPreviewState(route,full,timing,sid,true,diag).available);
 check(!localPreviewState(route,full,timing,sid,false,diag).available);
 check(!localPreviewState({...route,terrainFollowing:{...route.terrainFollowing,maxDurationS:full.durationS-1}},
        full,timing,sid,true,diag).available);
}
`,editor);
assert.ok(unifiedMainQml.includes('transitRequired:true'));
assert.ok(unifiedMainQml.includes('transit:missionProfileWindow.transitPlan'));
console.log('MT-01 SIL vertical departure and return / stale pad / totals / XYZ / replay gates PASS');
