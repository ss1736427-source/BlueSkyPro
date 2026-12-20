#include "../src/NotamGeometryEngine.h"
#include <QCoreApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <cassert>
int main(int argc,char**argv){
 QCoreApplication app(argc,argv);
 auto signedTwiceArea=[](const QJsonArray &ring){double area=0.0;for(int i=0;i+1<ring.size();++i){const auto a=ring.at(i).toArray(),b=ring.at(i+1).toArray();area+=a.at(0).toDouble()*b.at(1).toDouble()-b.at(0).toDouble()*a.at(1).toDouble();}return area;};
 QVariantMap p{{"id","V7637/26"},{"originalText","E)AIRSPACE CLSD WI AREA: 433650N0393600E-433539N0394029E-433438N0394038E-433338N0394213E-433020N0393900E-433650N0393600E\nF)GND\nG)6000M AGL"},{"lowerLimitRaw","GND"},{"upperLimitRaw","6000M AGL"}};
 auto a=NotamGeometryEngine::normalize(p);assert(a["geometryValidated"].toBool());assert(a["lowerDatum"].toString()=="AGL");assert(a["upperDatum"].toString()=="AGL");assert(qAbs(a["lowerMeters"].toDouble())<0.001);assert(qAbs(a["upperMeters"].toDouble()-6000.0)<0.001);auto g=QJsonDocument::fromJson(a["geometryJson"].toString().toUtf8()).object();assert(g["type"].toString()=="Polygon");assert(g["coordinates"].toArray().first().toArray().size()==6);
 assert(a["notamInterpretationVersion"].toInt()==1);
 assert(a["restrictionClass"].toString()=="PROHIBITED");
 assert(a["interpretationState"].toString()=="CONFIRMED");
 assert(a["planningComponents"].toList().size()==1);
 assert(a["planningComponents"].toList().first().toMap()["coordinates"].toList().size()==6);
 QVariantMap c{{"originalText","E)RESTRICTED AREA RADIUS 2NM CENTRE 433650N0393600E\nF)GND\nG)3000FT AGL"},{"lowerLimitRaw","GND"},{"upperLimitRaw","3000FT AGL"}};
 auto b=NotamGeometryEngine::normalize(c);assert(b["geometryValidated"].toBool());assert(QJsonDocument::fromJson(b["geometryJson"].toString().toUtf8()).object()["coordinates"].toArray().first().toArray().size()==73);
 assert(b["restrictionClass"].toString()=="CONDITIONAL");
 assert(b["interpretationState"].toString()=="AMBIGUOUS");
 assert(!b["planningComponents"].toList().isEmpty());
 // A raw Polygon with disjoint rings is malformed GeoJSON: the second
 // ring is not a hole, so preserve it as a separate polygon component.
 QVariantMap disjointRings{{"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[39.0,43.0],[39.2,43.0],[39.2,43.2],[39.0,43.0]],[[40.0,43.0],[40.2,43.0],[40.2,43.2],[40.0,43.0]]]})")}};
 auto disjointResult=NotamGeometryEngine::normalize(disjointRings);
 auto disjointGeometry=QJsonDocument::fromJson(disjointResult["geometryJson"].toString().toUtf8()).object();
 assert(disjointGeometry["type"].toString()=="MultiPolygon");
 assert(disjointGeometry["coordinates"].toArray().size()==2);
 for(const auto &polygonValue:disjointGeometry["coordinates"].toArray())assert(signedTwiceArea(polygonValue.toArray().first().toArray())>0.0);
 QVariantMap bowTie{{"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[39.0,43.0],[40.0,44.0],[39.0,44.0],[40.0,43.0],[39.0,43.0]]]})")}};
 auto bowTieResult=NotamGeometryEngine::normalize(bowTie);
 assert(bowTieResult["geometryJson"].toString().isEmpty());
 // Degenerate rings with repeated vertices or zero area must not reach either renderer.
 QVariantMap collapsed{{"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[39.0,43.0],[39.1,43.1],[39.2,43.2],[39.0,43.0]]]})")}};
 auto collapsedResult=NotamGeometryEngine::normalize(collapsed);
 assert(collapsedResult["geometryJson"].toString().isEmpty());
 QVariantMap repeatedVertices{{"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[39.0,43.0],[39.0,43.0],[39.2,43.0],[39.2,43.2],[39.0,43.0]]]})")}};
 auto repeatedResult=NotamGeometryEngine::normalize(repeatedVertices);
 assert(!repeatedResult["geometryJson"].toString().isEmpty());
 auto repeatedGeometry=QJsonDocument::fromJson(repeatedResult["geometryJson"].toString().toUtf8()).object();
 assert(repeatedGeometry["coordinates"].toArray().first().toArray().size()==4);
 auto plane=NotamGeometryEngine::conservativeUpperPlane(300.0,2400.0,2200.0);
 assert(plane["valid"].toBool());
 assert(qAbs(plane["upperPlaneMeters"].toDouble()-2500.0)<0.001);
 assert(!plane["adjustedToTerrainPeak"].toBool());
 auto flat=NotamGeometryEngine::conservativeUpperPlane(300.0,2800.0,2100.0);
 assert(flat["valid"].toBool());
 assert(flat["status"].toString()=="FLAT_SOURCE_HEIGHT_PLANE");
 assert(!flat["adjustedToTerrainPeak"].toBool());
 assert(qAbs(flat["sourceUpperPlaneMeters"].toDouble()-2400.0)<0.001);
 assert(qAbs(flat["upperPlaneMeters"].toDouble()-2400.0)<0.001);
 auto invalidTerrain=NotamGeometryEngine::conservativeUpperPlane(2500.0,2400.0,3000.0);
 assert(!invalidTerrain["valid"].toBool());
 // Compound NOTAM: one closed area plus two explicit circles must remain
 // three independent polygon components. Mixed vertical datums must fail closed.
 QVariantMap compound{{"originalText",
 "E)AIRSPACE CLSD AS FLW:\n"
 "1. AREA: 444741N0413513E-444145N0420555E-443855N0420723E-\n"
 "   443406N0422158E-444741N0413513E\n"
 "   650M AMSL-950M AMSL.\n"
 "2. WI CIRCLE RADIUS 1KM CENTRE 444310N0414605E\n"
 "   GND-950M AMSL.\n"
 "3. WI CIRCLE RADIUS 2KM CENTRE 443233N0422500E\n"
 "   GND-950M AMSL.\n"
 "F)GND G)950M AMSL"}};
 auto compoundResult=NotamGeometryEngine::normalize(compound);
 auto compoundGeometry=QJsonDocument::fromJson(compoundResult["geometryJson"].toString().toUtf8()).object();
 assert(compoundGeometry["type"].toString()=="MultiPolygon");
 auto components=compoundGeometry["coordinates"].toArray();
 assert(components.size()==3);
 assert(components.at(0).toArray().first().toArray().size()==5);
 assert(components.at(1).toArray().first().toArray().size()==73);
 assert(components.at(2).toArray().first().toArray().size()==73);
 assert(!compoundResult["geometryValidated"].toBool());
 assert(compoundResult["restrictionGeometryStatus"].toString()=="MISSING_OR_INCOMPATIBLE_VERTICAL_BOUNDS");


 // The fixture deliberately uses literal escaped \\n sequences rather than actual line breaks.\n // Full V7687/26 pattern: one AREA and five circles are repeated in a second
 // numbered AS FLW block. Keep six unique components, not twelve, and never
 // connect circle centres to the AREA boundary.
 QVariantMap v7687{{"originalText",
 "E)AIRSPACE CLSD AS FLW:\\n"
 "1. AREA: 444741N0413513E-444145N0420555E-443855N0420723E-\\n"
 "   443406N0422158E-443851N0422546E-443810N0422731E-\\n"
 "   442713N0422933E-443527N0420327E-443123N0415916E-\\n"
 "   442410N0415905E-442358N0415551E-443053N0415510E-\\n"
 "   443059N0415118E-443240N0415120E-443301N0415517E-\\n"
 "   443700N0415906E-443845N0415634E-443853N0415712E-\\n"
 "   443906N0415734E-443923N0415748E-443944N0415751E-\\n"
 "   444004N0415743E-444022N0415723E-444032N0415654E-\\n"
 "   444032N0415623E-444024N0415555E-444010N0415536E-\\n"
 "   443951N0415524E-443937N0415524E-444107N0415316E-\\n"
 "   444249N0414250E-443524N0414104E-443505N0413529E-\\n"
 "   444100N0413043E-444423N0413334E-444741N0413513E\\n"
 "   650M AMSL-950M AMSL.\\n"
 "2. WI CIRCLE RADIUS 1KM CENTRE 444310N0414605E\\n"
 "3. WI CIRCLE RADIUS 1KM CENTRE 443716N0420449E\\n"
 "4. WI CIRCLE RADIUS 2KM CENTRE 443233N0422500E\\n"
 "5. WI CIRCLE RADIUS 2KM CENTRE 443632N0420713E\\n"
 "6. WI CIRCLE RADIUS 2KM CENTRE 443528N0422419E\\n"
 "  F)GND G)950M AMSL\\n"
 "E)AIRSPACE CLSD AS FLW:\\n"
 "7. AREA: 444741N0413513E-444145N0420555E-443855N0420723E-\\n"
 "   443406N0422158E-443851N0422546E-443810N0422731E-\\n"
 "   442713N0422933E-443527N0420327E-443123N0415916E-\\n"
 "   442410N0415905E-442358N0415551E-443053N0415510E-\\n"
 "   443059N0415118E-443240N0415120E-443301N0415517E-\\n"
 "   443700N0415906E-443845N0415634E-443853N0415712E-\\n"
 "   443906N0415734E-443923N0415748E-443944N0415751E-\\n"
 "   444004N0415743E-444022N0415723E-444032N0415654E-\\n"
 "   444032N0415623E-444024N0415555E-444010N0415536E-\\n"
 "   443951N0415524E-443937N0415524E-444107N0415316E-\\n"
 "   444249N0414250E-443524N0414104E-443505N0413529E-\\n"
 "   444100N0413043E-444423N0413334E-444741N0413513E\\n"
 "   650M AMSL-950M AMSL.\\n"
 "8. WI CIRCLE RADIUS 1KM CENTRE 444310N0414605E\\n"
 "9. WI CIRCLE RADIUS 1KM CENTRE 443716N0420449E\\n"
 "10. WI CIRCLE RADIUS 2KM CENTRE 443233N0422500E\\n"
 "11. WI CIRCLE RADIUS 2KM CENTRE 443632N0420713E\\n"
 "12. WI CIRCLE RADIUS 2KM CENTRE 443528N0422419E\\n"
 "  F)GND G)950M AMSL"},
 {"lowerLimitRaw","GND"},{"upperLimitRaw","950M AMSL"}};
 auto v7687Result=NotamGeometryEngine::normalize(v7687);
 auto v7687Geo=QJsonDocument::fromJson(v7687Result["geometryJson"].toString().toUtf8()).object();
 assert(v7687Geo["type"].toString()=="MultiPolygon");
 auto v7687Parts=v7687Geo["coordinates"].toArray();
 assert(v7687Parts.size()==6);
 assert(v7687Parts.at(0).toArray().first().toArray().size()>30);
 for(int i=1;i<v7687Parts.size();++i)
   assert(v7687Parts.at(i).toArray().first().toArray().size()==73);

 // Valid upstream FAA area geometry is authoritative: a partial formatted-text
 // interpretation must not replace or shrink the source polygon.
 QVariantMap authoritative{{"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[41.68,44.00],[41.75,44.00],[41.75,44.05],[41.68,44.00]]]})")},
                           {"originalText","E)AIRSPACE CLSD AS FLW:\\n1. AREA: 441500N0413000E-441600N0413100E-"},
                           {"lowerLimitRaw","SFC"},{"upperLimitRaw","2250M AMSL"}};
 auto authoritativeResult=NotamGeometryEngine::normalize(authoritative);
 auto authoritativeGeo=QJsonDocument::fromJson(authoritativeResult["geometryJson"].toString().toUtf8()).object();
 assert(authoritativeGeo["type"].toString()=="Polygon");
 auto authoritativeRing=authoritativeGeo["coordinates"].toArray().first().toArray();
 assert(authoritativeRing.size()==4);
 assert(qAbs(authoritativeRing.at(1).toArray().at(0).toDouble()-41.75)<1e-8);

 // A valid source Polygon remains authoritative even when the formatted
 // NOTAM text contains a different, independently parseable area. Preserve
 // its coordinates exactly; the map and planning components share that geometry.
 QVariantMap sourceWins{{"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[0.0008,0.0008],[0.0012,0.0008],[0.0012,0.0012],[0.0008,0.0012],[0.0008,0.0008]]]})")},
                        {"originalText","E) AIRSPACE CLSD WI AREA: 0008N00008E-0008N00012E-0012N00012E-0012N00008E-0008N00008E\\nF)GND\\nG)150M AGL"},
                        {"lowerLimitRaw","GND"},{"upperLimitRaw","150M AGL"}};
 auto sourceWinsResult=NotamGeometryEngine::normalize(sourceWins);
 auto sourceWinsGeo=QJsonDocument::fromJson(sourceWinsResult["geometryJson"].toString().toUtf8()).object();
 assert(sourceWinsResult["geometryType"].toString()=="Polygon");
 assert(sourceWinsResult["geometryValidated"].toBool());
 assert(sourceWinsResult["geometryProvenance"].toString()=="SOURCE_GEOJSON");
 assert(sourceWinsResult["interpretationState"].toString()=="CONFIRMED");
 const QJsonArray sourceWinsRing=sourceWinsGeo["coordinates"].toArray().first().toArray();
 assert(sourceWinsRing.size()==5);
 assert(qAbs(sourceWinsRing.at(0).toArray().at(0).toDouble()-0.0008)<1e-12);
 assert(qAbs(sourceWinsRing.at(1).toArray().at(0).toDouble()-0.0012)<1e-12);
 assert(sourceWinsResult["planningComponents"].toList().size()==1);
 const QVariantList planningRing=sourceWinsResult["planningComponents"].toList().first().toMap()["coordinates"].toList();
 assert(planningRing.size()==sourceWinsRing.size());
 for(int i=0;i<sourceWinsRing.size();++i) {
   const QJsonArray mapPoint=sourceWinsRing.at(i).toArray();
   const QVariantList planningPoint=planningRing.at(i).toList();
   assert(qAbs(mapPoint.at(0).toDouble()-planningPoint.at(0).toDouble())<1e-12);
   assert(qAbs(mapPoint.at(1).toDouble()-planningPoint.at(1).toDouble())<1e-12);
 }
 // Authoritative MultiPolygon must remain byte-for-coordinate equivalent in
 // the map projection while each polygon becomes an independent planner component.
 QVariantMap multiPolygon{{"id","N-MULTI-001"},
   {"geometryJson",QStringLiteral(R"({"type":"MultiPolygon","coordinates":[[[[10.0,50.0],[10.2,50.0],[10.2,50.2],[10.0,50.0]]],[[[11.0,51.0],[11.2,51.0],[11.2,51.2],[11.0,51.0]]]]})")},
   {"originalText","E) AIRSPACE CLSD WI AREA\\nF)GND\\nG)150M AGL"},
   {"lowerLimitRaw","GND"},{"upperLimitRaw","150M AGL"}};
 auto multiResult=NotamGeometryEngine::normalize(multiPolygon);
 auto multiGeo=QJsonDocument::fromJson(multiResult["geometryJson"].toString().toUtf8()).object();
 assert(multiGeo["type"].toString()=="MultiPolygon");
 assert(multiGeo["coordinates"].toArray().size()==2);
 assert(multiResult["planningComponents"].toList().size()==2);
 assert(multiResult["planningComponents"].toList().at(0).toMap()["componentId"].toString()=="N-MULTI-001-COMP-1");
 assert(multiResult["planningComponents"].toList().at(1).toMap()["componentId"].toString()=="N-MULTI-001-COMP-2");
 // Interior rings remain intact for map display, but are explicitly marked
 // unsupported in the planner projection (the bridge must fail closed).
 QVariantMap polygonWithHole{{"id","N-HOLE-001"},
   {"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[0.0,0.0],[0.02,0.0],[0.02,0.02],[0.0,0.02],[0.0,0.0]],[[0.005,0.005],[0.015,0.005],[0.015,0.015],[0.005,0.015],[0.005,0.005]]]})")},
   {"originalText","E) AIRSPACE CLSD WI AREA\\nF)GND\\nG)150M AGL"},
   {"lowerLimitRaw","GND"},{"upperLimitRaw","150M AGL"}};
 auto holeResult=NotamGeometryEngine::normalize(polygonWithHole);
 auto holeGeo=QJsonDocument::fromJson(holeResult["geometryJson"].toString().toUtf8()).object();
 assert(holeGeo["type"].toString()=="Polygon");
 assert(holeGeo["coordinates"].toArray().size()==2);
 assert(signedTwiceArea(holeGeo["coordinates"].toArray().at(0).toArray())>0.0);
 assert(signedTwiceArea(holeGeo["coordinates"].toArray().at(1).toArray())<0.0);
 assert(holeResult["planningComponents"].toList().size()==1);
 assert(holeResult["planningComponents"].toList().first().toMap()["interiorRingCount"].toInt()==1);
 QVariantMap bad{{"text","Informational NOTAM only"}};auto d=NotamGeometryEngine::normalize(bad);assert(!d["geometryValidated"].toBool());
 // Non-area GeoJSON must remain available to the map's point/line layers, but
 // must never be reported as a validated airspace polygon.
 QVariantMap point{{"geometryJson",QStringLiteral(R"({"type":"Point","coordinates":[39.6,43.6]})")}};
 auto pointResult=NotamGeometryEngine::normalize(point);
 assert(pointResult["geometryType"].toString()=="Point");
 assert(!pointResult["geometryJson"].toString().isEmpty());
 assert(!pointResult["geometryValidated"].toBool());
 assert(pointResult["restrictionGeometryStatus"].toString()=="DISPLAY_ONLY_NON_AREA_GEOMETRY");
 QVariantMap line{{"geometryJson",QStringLiteral(R"({"type":"LineString","coordinates":[[39.6,43.6],[39.7,43.7]]})")}};
 auto lineResult=NotamGeometryEngine::normalize(line);
 assert(lineResult["geometryType"].toString()=="LineString");
 assert(!lineResult["geometryJson"].toString().isEmpty());
 assert(!lineResult["geometryValidated"].toBool());
 assert(lineResult["restrictionGeometryStatus"].toString()=="DISPLAY_ONLY_NON_AREA_GEOMETRY");
 QVariantMap qline{{"originalText","Q)URRV/QRTCA/IV/BO/W/000/999/4334N03938E004\\nF)GND\\nG)6000M AGL"}};auto q=NotamGeometryEngine::normalize(qline);assert(q["geometryJson"].toString().isEmpty());assert(!q["geometryValidated"].toBool());
 // Flight-level NOTAMs regain their map volume without being promoted to
 // safety-validated geometry: pressure altitude is display-only until converted
 // against a verified atmospheric reference.
 QVariantMap groundToFl{{"id","N-FL-GROUND-001"},
   {"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[39.0,43.0],[39.2,43.0],[39.2,43.2],[39.0,43.0]]]})")},
   {"originalText","E)AIRSPACE CLSD WI AREA\\nF)GND\\nG)FL200"},
   {"lowerLimitRaw","GND"},{"upperLimitRaw","FL200"}};
 auto groundToFlResult=NotamGeometryEngine::normalize(groundToFl);
 assert(groundToFlResult["verticalDisplayEligible"].toBool());
 assert(groundToFlResult["verticalDisplayOnly"].toBool());
 assert(groundToFlResult["verticalDisplayMode"].toString()=="GROUND_TO_FL_VISUAL_ONLY");
 assert(!groundToFlResult["geometryValidated"].toBool());
 assert(groundToFlResult["lowerDatum"].toString()=="AGL");
 assert(groundToFlResult["upperDatum"].toString()=="FL");
 assert(qAbs(groundToFlResult["upperMeters"].toDouble()-6096.0)<0.01);
 assert(groundToFlResult["planningComponents"].toList().first().toMap()["geometryValidated"].toBool()==false);

 QVariantMap flBand{{"id","N-FL-BAND-001"},
   {"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[39.0,43.0],[39.2,43.0],[39.2,43.2],[39.0,43.0]]]})")},
   {"originalText","E)AIRSPACE CLSD WI AREA\\nF)FL050\\nG)FL200"},
   {"lowerLimitRaw","FL050"},{"upperLimitRaw","FL200"}};
 auto flBandResult=NotamGeometryEngine::normalize(flBand);
 assert(flBandResult["verticalDisplayEligible"].toBool());
 assert(flBandResult["verticalDisplayOnly"].toBool());
 assert(flBandResult["verticalDisplayMode"].toString()=="FL_BAND_VISUAL_ONLY");
 assert(!flBandResult["geometryValidated"].toBool());
 assert(qAbs(flBandResult["lowerMeters"].toDouble()-1524.0)<0.01);
 assert(qAbs(flBandResult["upperMeters"].toDouble()-6096.0)<0.01);

 QVariantMap mixedDatum{{"id","N-MIXED-001"},
   {"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[39.0,43.0],[39.2,43.0],[39.2,43.2],[39.0,43.0]]]})")},
   {"originalText","E)AIRSPACE CLSD WI AREA\\nF)500M AMSL\\nG)FL200"},
   {"lowerLimitRaw","500M AMSL"},{"upperLimitRaw","FL200"}};
 auto mixedDatumResult=NotamGeometryEngine::normalize(mixedDatum);
 assert(!mixedDatumResult["verticalDisplayEligible"].toBool());
 assert(!mixedDatumResult["geometryValidated"].toBool());

 // Structured fields take priority over a translation. Both one-line and
 // split F/G items must still work when the source omits structured limits.
 auto limitsOnly=groundToFl;
 limitsOnly.remove("lowerLimitRaw");
 limitsOnly.remove("upperLimitRaw");
 for (const auto &bounds : {"F) SFC G) FL105", "  F)SFC   G)FL105)", "F) SFC\r\n  G) FL105",
                            "f) SFC\\ng) FL105"}) {
     limitsOnly["originalText"]=QStringLiteral("E) AIRSPACE CLSD\n")+bounds;
     const auto parsed=NotamGeometryEngine::normalize(limitsOnly);
     assert(parsed["lowerLimitRaw"]=="SFC" && parsed["upperLimitRaw"]=="FL105");
     assert(parsed["verticalDisplayMode"]=="GROUND_TO_FL_VISUAL_ONLY");
     assert(!parsed["geometryValidated"].toBool());
 }
 limitsOnly["originalText"]="E) AIRSPACE CLSD\nF) 1500FT AGL G) FL105";
 const auto mixedAgl=NotamGeometryEngine::normalize(limitsOnly);
 assert(mixedAgl["verticalDisplayEligible"].toBool() && mixedAgl["verticalDisplayOnly"].toBool());
 assert(mixedAgl["verticalDisplayMode"]=="AGL_TO_FL_VISUAL_ONLY");
 assert(qAbs(mixedAgl["lowerMeters"].toDouble()-457.2)<0.001);
 assert(qAbs(mixedAgl["upperMeters"].toDouble()-3200.4)<0.001);
 assert(!mixedAgl["geometryValidated"].toBool());
 assert(!mixedAgl["planningComponents"].toList().first().toMap()["geometryValidated"].toBool());
 limitsOnly["upperLimitRaw"]="3000FT AMSL";
 const auto mixedAmsl=NotamGeometryEngine::normalize(limitsOnly);
 assert(mixedAmsl["verticalDisplayMode"]=="AGL_TO_AMSL_VISUAL_ONLY");
 assert(mixedAmsl["verticalDisplayOnly"].toBool() && !mixedAmsl["geometryValidated"].toBool());
 for (const auto &bad : {"FL010","UNL","UNKNOWN","1000FT AMSL"}) {
     limitsOnly["upperLimitRaw"]=bad;
     const auto flatOnly=NotamGeometryEngine::normalize(limitsOnly);
     assert(!flatOnly["verticalDisplayEligible"].toBool() && !flatOnly["geometryValidated"].toBool());
 }

 // Ground-to-AMSL is a valid visual volume when the terrain model can anchor
 // its lower boundary. It remains display-only and is not safety-validated.
 QVariantMap groundToAmsl{{"id","N-GROUND-AMSL-001"},
   {"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[39.0,43.0],[39.2,43.0],[39.2,43.2],[39.0,43.0]]]})")},
   {"originalText","E)AIRSPACE CLSD WI AREA\\nF)GND\\nG)1500M AMSL"},
   {"lowerLimitRaw","GND"},{"upperLimitRaw","1500M AMSL"}};
 auto groundToAmslResult=NotamGeometryEngine::normalize(groundToAmsl);
 assert(groundToAmslResult["verticalDisplayEligible"].toBool());
 assert(groundToAmslResult["verticalDisplayOnly"].toBool());
 assert(groundToAmslResult["verticalDisplayMode"].toString()=="GROUND_TO_AMSL_VISUAL_ONLY");
 assert(!groundToAmslResult["geometryValidated"].toBool());
 assert(groundToAmslResult["lowerDatum"].toString()=="AGL");
 assert(groundToAmslResult["upperDatum"].toString()=="AMSL");
 assert(qAbs(groundToAmslResult["upperMeters"].toDouble()-1500.0)<0.01);

 
 // A ground-referenced lower bound plus an upper numeric limit without an
 // explicit datum is displayable as a visual-only volume, never safety-valid.
 QVariantMap groundToUnspecified{{"id","N-GROUND-UNSPECIFIED-001"},
   {"geometryJson",QStringLiteral(R"({"type":"Polygon","coordinates":[[[39.0,43.0],[39.2,43.0],[39.2,43.2],[39.0,43.0]]]})")},
   {"originalText","E)AIRSPACE CLSD WI AREA\\nF)GND\\nG)950M"},
   {"lowerLimitRaw","GND"},{"upperLimitRaw","950M"}};
 auto groundToUnspecifiedResult=NotamGeometryEngine::normalize(groundToUnspecified);
 assert(groundToUnspecifiedResult["verticalDisplayEligible"].toBool());
 assert(groundToUnspecifiedResult["verticalDisplayOnly"].toBool());
 assert(groundToUnspecifiedResult["verticalDisplayMode"].toString()=="GROUND_TO_UNREFERENCED_HEIGHT_VISUAL_ONLY");
 assert(!groundToUnspecifiedResult["geometryValidated"].toBool());
 assert(groundToUnspecifiedResult["upperDatum"].toString()=="UNSPECIFIED");
 assert(qAbs(groundToUnspecifiedResult["upperMeters"].toDouble()-950.0)<0.01);


 // LRBB line coordinates describe a centreline, not a ring. A two-point
 // east/west leg on the equator is 5 NM (9260 m) wide on each side.
 const auto interpret=[](const QString &description) {
     return NotamGeometryEngine::normalize({{"originalText", "E) " + description + "\nF) GND\nG) 150M AGL"},
         {"text", description}, {"lowerLimitRaw","GND"}, {"upperLimitRaw","150M AGL"}});
 };
 const auto ringsOf=[](const QVariantMap &record) {
     return QJsonDocument::fromJson(record.value("geometryJson").toString().toUtf8())
         .object().value("coordinates").toArray();
 };
 const QString prefix="AIRSPACE CLSD WI AREA BOUNDED BY 5NM EITHER SIDE\n"
                      "OF A STRAIGHT LINE CONNECTING THE FLW POINTS OF COORD:\n";
 const auto band=interpret(prefix+"000000N0000000E-000000N0010000E");
 assert(band["restrictionGeometryStatus"]=="DISPLAY_ONLY_CORRIDOR");
 assert(!band["geometryValidated"].toBool());
 assert(band["interpretationState"]=="AMBIGUOUS");
 assert(band["planningComponents"].toList().isEmpty());
 auto m0097=NotamGeometryEngine::normalize({{"originalText",prefix+
     "463000N0235309E-460253N0250514E-442446N0293646E\nF) 1500FT AGL G) FL105"}});
 assert(m0097["restrictionGeometryStatus"]=="DISPLAY_ONLY_CORRIDOR");
 assert(m0097["verticalDisplayEligible"].toBool() && m0097["verticalDisplayOnly"].toBool());
 assert(!m0097["geometryValidated"].toBool() && m0097["planningComponents"].toList().isEmpty());
 assert(ringsOf(band).size()==1);
 double minimum=90, maximum=-90;
 const auto bandRing=ringsOf(band).first().toArray();
 for (const auto &value : bandRing) {
     const double lat=value.toArray().at(1).toDouble();
     minimum=qMin(minimum,lat);
     maximum=qMax(maximum,lat);
 }
 assert(qAbs(maximum*110574.0-9260.0)<2 && qAbs(minimum*110574.0+9260.0)<2);

 const auto openLine=interpret(prefix+"463000N0235309E-460253N0250514E-442446N0293646E");
 assert(ringsOf(openLine).size()==1 && ringsOf(openLine).first().toArray().size()>50);
 const auto loop=interpret(prefix+"442332N0274336E-442146N0272328E-450200N0263522E-453535N0262054E\n"
                                  "454842N0264553E-452920N0272912E-443512N0275617E-442332N0274336E");
 assert(ringsOf(loop).size()==2);
 assert(signedTwiceArea(ringsOf(loop).first().toArray())>0);
 assert(signedTwiceArea(ringsOf(loop).last().toArray())<0);
 const auto crossing=interpret(prefix+"440000N0270000E-450000N0280000E-450000N0270000E-440000N0280000E");
 assert(!ringsOf(crossing).isEmpty());
 for (const auto &invalid : {"440000N0270000E", "440000N0270000E-450000N0280000E-447000N0290000E",
                             "440000N0270000E-450000N0280000E-BAD-443000N0270000E"}) {
     auto rejected=interpret(prefix+invalid);
     assert(rejected["geometryJson"].toString().isEmpty());
     assert(rejected["restrictionGeometryStatus"]=="CORRIDOR_UNRESOLVED");
 }

 const auto circleNM=interpret("CIRCLE CENTERED ON POINT OF COORD 000000N0000000E WITH 2NM RADIUS");
 const auto circleKM=interpret("CIRCLE CENTRED ON POINT OF COORD 000000N0000000E WITH 2KM RADIUS");
 const auto circleM=interpret("WI 200M RADIUS CENTERED ON 000000N 0000000E");
 const auto radiusMetres=[&](const QVariantMap &value) {
     const auto exterior=ringsOf(value).first().toArray();
     assert(exterior.size()==73 && exterior.first()==exterior.last());
     return qAbs(exterior.first().toArray().first().toDouble())*111319.49;
 };
 assert(qAbs(radiusMetres(circleNM)-3704)<0.1);
 assert(qAbs(radiusMetres(circleKM)-2000)<0.1);
 assert(qAbs(radiusMetres(circleM)-200)<0.1);
 for (const auto &clipped : {
         "AREA: 451745N0284737E-UKRAINIAN BORDER-451302N0293942E-451109N0294812E",
         "AREA: 460617N0280720E-460705N0275910E-452917N0275914E EXCEPT CHISINAU FIR",
         "AREA: 435752N0254000E-434140N0254000E-440239N0262248E EXCEPT SOFIA FIR",
         "CIRCLE CENTERED ON POINT OF COORD 453437N0275451E WITH 20NM RADIUS LIMITED BY FIR BOUNDARY"}) {
     const auto unresolved=interpret(clipped);
     assert(unresolved["restrictionGeometryStatus"]=="BOUNDARY_DATA_REQUIRED");
     assert(unresolved["geometryJson"].toString().isEmpty());
     assert(unresolved["interpretationState"]=="AMBIGUOUS");
     assert(unresolved["planningComponents"].toList().isEmpty());
 }
 auto sourceBand=sourceWins;
 sourceBand["originalText"]=prefix+"440000N0270000E-450000N0280000E";
 assert(NotamGeometryEngine::normalize(sourceBand)["geometryJson"]==sourceWinsResult["geometryJson"]);

 return 0;
}
