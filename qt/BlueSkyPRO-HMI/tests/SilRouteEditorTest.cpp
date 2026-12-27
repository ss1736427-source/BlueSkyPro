#include <QCoreApplication>
#include <QFile>
#include <QJSEngine>
#include <QVariantList>
#ifdef NDEBUG
#undef NDEBUG
#endif
#include <cassert>

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QFile file(QStringLiteral(":/qml/SilRouteEditor.js"));
    assert(file.open(QIODevice::ReadOnly));
    QJSEngine engine;
    auto loaded = engine.evaluate(QString::fromUtf8(file.readAll()));
    assert(!loaded.isError());
    const QVariantList variantPoints{
        QVariantMap{{QStringLiteral("waypointId"), QStringLiteral("A")}},
        QVariantMap{{QStringLiteral("waypointId"), QStringLiteral("B")}}
    };
    engine.globalObject().setProperty(QStringLiteral("variantPoints"),
                                     engine.toScriptValue(variantPoints));
    const auto variantTest = engine.evaluate(QStringLiteral(
        "var normalized=normalizeRoute({routeId:'r',waypoints:variantPoints});"
        "!!normalized && Array.isArray(normalized.waypoints) && "
        "normalized.waypoints[1].waypointId==='B'"));
    assert(!variantTest.isError() && variantTest.toBool());
    const auto test = engine.evaluate(QStringLiteral(R"JS(
const base={generatorId:'MT01-SIL-PREVIEW',routeId:'r',routeVersion:'v1',
 calculationInputVersion:'i1',missionId:'m',missionVersion:'1',
 constraints:{minimumAltitudeM:20,maximumAltitudeM:100},
 waypoints:[{waypointId:'A',latitudeDeg:46,longitudeDeg:7,altitudeM:50,mandatory:true},
 {waypointId:'B',latitudeDeg:46.001,longitudeDeg:7,altitudeM:50,mandatory:false},
 {waypointId:'C',latitudeDeg:46.002,longitudeDeg:7,altitudeM:50,mandatory:true}],
 segments:[{nominalSpeedMps:8},{nominalSpeedMps:7}]};
function check(x){if(!x)throw Error('SIL draft contract');}
var e=edit(base,{kind:'position',id:'B',latitude:46.001,longitude:7.001},1);
check(e && e.route.waypoints[1].longitudeDeg===7.001 && base.waypoints[1].longitudeDeg===7);
check(e.route.routeVersion==='v1-draft-1' && !sameRevision(base,e.route));
check(!edit(base,{kind:'position',id:'A',latitude:46.001,longitude:7},1));
check(!edit(base,{kind:'altitude',id:'B',altitude:101},1));
e=edit(e.route,{kind:'altitude',id:'B',altitude:60},2);
check(e.route.waypoints[1].altitudeM===60 && e.route.trajectoryGeometryComplete===false);
e=edit(e.route,{kind:'mandatory',id:'B',value:true},3);
check(e.route.waypoints[1].mandatory);
e=edit(e.route,{kind:'insert',progress:0.23},4);
check(e.route.waypoints.length===4 && e.route.segments.length===3);
check(e.route.waypoints[1].waypointId==='SIL-MANDATORY-4' && e.route.waypoints[1].mandatory);
check(e.route.waypoints[0].waypointId==='A' && e.route.waypoints[3].waypointId==='C');
e=edit(e.route,{kind:'mandatory',id:'B',value:false},5);
check(e.route.waypoints.find(p=>p.waypointId==='B').mandatory===false);
check(e.route.routeVersion==='v1-draft-5');
true
)JS"));
    assert(!test.isError() && test.toBool());
    return 0;
}
