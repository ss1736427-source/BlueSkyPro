// Exercise the same pure screen-space functions embedded in the production QML.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
const qml=fs.readFileSync(new URL('../qml/MapTilerWebMap.qml',import.meta.url),'utf8');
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
