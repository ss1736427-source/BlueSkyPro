#include "NotamGeometryEngine.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QRegularExpression>
#include <QSet>
#include <QStringList>
#include <QVariantList>
#include <QVector>
#include <QtMath>
#include <cmath>
#include <memory>
#include <geodesic.h>
#include <ogr_geometry.h>

namespace {
struct Coord { double lat=0, lon=0; bool ok=false; };
Coord coord(const QString &s) {
    static const QRegularExpression re(QStringLiteral("(\\d{2})(\\d{2})(\\d{2})?([NS])\\s*(\\d{3})(\\d{2})(\\d{2})?([EW])"), QRegularExpression::CaseInsensitiveOption);
    auto m=re.match(s); if(!m.hasMatch() || m.capturedLength()!=s.size()) return {};
    for (int i : {2, 3, 6, 7}) if (m.captured(i).toInt() >= 60) return {};
    double a=m.captured(1).toDouble()+m.captured(2).toDouble()/60.0+m.captured(3).toDouble()/3600.0;
    double b=m.captured(5).toDouble()+m.captured(6).toDouble()/60.0+m.captured(7).toDouble()/3600.0;
    if(a>90||b>180)return {};
    if(m.captured(4).compare("S",Qt::CaseInsensitive)==0)a=-a;
    if(m.captured(8).compare("W",Qt::CaseInsensitive)==0)b=-b;
    return {a,b,true};
}
bool alt(QString s,double &m,QString &datum) {
    s=s.trimmed().toUpper();
    if(s=="GND"||s=="SFC"){m=0;datum="AGL";return true;}
    static const QRegularExpression fl(QStringLiteral("^FL\\s*(\\d{2,3})$"));
    auto f=fl.match(s);if(f.hasMatch()){m=f.captured(1).toDouble()*100*0.3048;datum="FL";return true;}
    static const QRegularExpression n(QStringLiteral("^(\\d+(?:[.,]\\d+)?)\\s*(FT|M)\\s*(AGL|AMSL|MSL)$"));
    auto x=n.match(s);
    if(x.hasMatch()) {
        m=x.captured(1).replace(',','.').toDouble()*(x.captured(2)=="FT"?0.3048:1.0);
        datum=x.captured(3)=="MSL"?"AMSL":x.captured(3);
        return true;
    }
    // Some source F/G limits carry a numeric unit but omit a vertical datum.
    // Preserve the numeric value for map-only display; never promote it to
    // AGL/AMSL validation without an explicit reference.
    static const QRegularExpression unreferenced(QStringLiteral("^(\\d+(?:[.,]\\d+)?)\\s*(FT|M)$"));
    const auto u=unreferenced.match(s);
    if(!u.hasMatch()) return false;
    m=u.captured(1).replace(',','.').toDouble()*(u.captured(2)=="FT"?0.3048:1.0);
    datum="UNSPECIFIED";
    return true;
}
QVariantMap activationSchedule(const QString &text) {
    static const QRegularExpression itemD(QStringLiteral("(?:^|\\n)\\s*D\\)\\s*([^\\r\\n]+)"),
                                         QRegularExpression::CaseInsensitiveOption);
    const auto item = itemD.match(text);
    if (!item.hasMatch()) {
        return {{QStringLiteral("status"), QStringLiteral("UNRESTRICTED")},
                {QStringLiteral("raw"), QString()},
                {QStringLiteral("days"), QVariantList{0, 1, 2, 3, 4, 5, 6}},
                {QStringLiteral("intervals"), QVariantList{{QVariantMap{
                    {QStringLiteral("startMinute"), 0},
                    {QStringLiteral("endMinute"), 1440}}}}}};
    }

    const QString raw = item.captured(1).trimmed().toUpper();
    QVariantMap result{{QStringLiteral("status"), QStringLiteral("UNSUPPORTED")},
                       {QStringLiteral("raw"), raw}};
    static const QRegularExpression timeRange(QStringLiteral("(\\d{4})\\s*-\\s*(\\d{4})"));
    const auto firstTime = timeRange.match(raw);
    if (!firstTime.hasMatch()) return result;

    QString dayText = raw.left(firstTime.capturedStart()).trimmed();
    QVariantList days;
    QVariantList monthDays;
    QVariantList monthDayRanges;
    const QMap<QString, int> weekday{{QStringLiteral("MON"), 1}, {QStringLiteral("TUE"), 2},
                                     {QStringLiteral("WED"), 3}, {QStringLiteral("THU"), 4},
                                     {QStringLiteral("FRI"), 5}, {QStringLiteral("SAT"), 6},
                                     {QStringLiteral("SUN"), 0}};
    const bool daily = dayText.contains(QStringLiteral("DAILY"))
        || dayText.contains(QStringLiteral("DLY"));
    QString dayRemainder = dayText;
    if (daily) {
        dayRemainder.replace(QRegularExpression(QStringLiteral("\\b(?:DAILY|DLY)\\b")), QString());
        for (int day = 0; day <= 6; ++day) days.push_back(day);
        dayRemainder.remove(QRegularExpression(QStringLiteral("[\\s,;/&]+")));
        if (!dayRemainder.isEmpty()) return result;
    } else {
        static const QRegularExpression dayRange(QStringLiteral("\\b(MON|TUE|WED|THU|FRI|SAT|SUN)(?:\\s*-\\s*(MON|TUE|WED|THU|FRI|SAT|SUN))?\\b"));
        auto dayMatch = dayRange.globalMatch(dayText);
        while (dayMatch.hasNext()) {
            const auto match = dayMatch.next();
            const int start = weekday.value(match.captured(1));
            const int end = match.captured(2).isEmpty() ? start : weekday.value(match.captured(2));
            int current = start;
            for (int count = 0; count < 7; ++count) {
                if (!days.contains(current)) days.push_back(current);
                if (current == end) break;
                current = (current + 1) % 7;
            }
        }
        dayRemainder.replace(dayRange, QString());
        static const QRegularExpression monthDayRange(QStringLiteral("\\b(0?[1-9]|[12]\\d|3[01])\\s*-\\s*(0?[1-9]|[12]\\d|3[01])\\b"));
        auto monthDayRangeMatch = monthDayRange.globalMatch(dayRemainder);
        while (monthDayRangeMatch.hasNext()) {
            const auto match = monthDayRangeMatch.next();
            monthDayRanges.push_back(QVariantMap{
                {QStringLiteral("startDay"), match.captured(1).toInt()},
                {QStringLiteral("endDay"), match.captured(2).toInt()}});
        }
        dayRemainder.remove(monthDayRange);
        static const QRegularExpression monthDay(QStringLiteral("\\b(0?[1-9]|[12]\\d|3[01])\\b"));
        auto monthDayMatch = monthDay.globalMatch(dayRemainder);
        while (monthDayMatch.hasNext()) {
            const auto match = monthDayMatch.next();
            const int value = match.captured(1).toInt();
            if (!monthDays.contains(value)) monthDays.push_back(value);
        }
        dayRemainder.remove(monthDay);
        dayRemainder.remove(QRegularExpression(QStringLiteral("[\\s,;/&]+")));
        if (!dayRemainder.isEmpty()) return result;
        if (!days.isEmpty() && (!monthDays.isEmpty() || !monthDayRanges.isEmpty())) return result;
        if (days.isEmpty() && monthDays.isEmpty() && monthDayRanges.isEmpty()) {
            for (int day = 0; day <= 6; ++day) days.push_back(day);
        }
    }

    const QString timeText = raw.mid(firstTime.capturedStart());
    QVariantList intervals;
    auto timeMatch = timeRange.globalMatch(timeText);
    while (timeMatch.hasNext()) {
        const auto match = timeMatch.next();
        auto minuteOfDay = [](const QString &value, bool allow2400, int &minutes) {
            const int hour = value.left(2).toInt();
            const int minute = value.mid(2, 2).toInt();
            if (minute > 59 || hour > 24 || (hour == 24 && (!allow2400 || minute != 0))) return false;
            minutes = hour * 60 + minute;
            return true;
        };
        int startMinute = 0;
        int endMinute = 0;
        if (!minuteOfDay(match.captured(1), false, startMinute)
            || !minuteOfDay(match.captured(2), true, endMinute)
            || startMinute == endMinute) return result;
        intervals.push_back(QVariantMap{{QStringLiteral("startMinute"), startMinute},
                                        {QStringLiteral("endMinute"), endMinute}});
    }
    if (intervals.isEmpty()) return result;
    QString timeRemainder = timeText;
    timeRemainder.remove(timeRange);
    timeRemainder.remove(QRegularExpression(QStringLiteral("\\bAND\\b|[\\s,;/&]+")));
    if (!timeRemainder.isEmpty()) return result;

    result[QStringLiteral("status")] = QStringLiteral("PARSED");
    result[QStringLiteral("days")] = days;
    if (!monthDays.isEmpty()) result[QStringLiteral("monthDays")] = monthDays;
    if (!monthDayRanges.isEmpty()) result[QStringLiteral("monthDayRanges")] = monthDayRanges;
    result[QStringLiteral("intervals")] = intervals;
    return result;
}
const geod_geodesic &wgs84() {
    static const auto ellipsoid = [] {
        geod_geodesic g;
        geod_init(&g, 6378137.0, 1.0 / 298.257223563);
        return g;
    }();
    return ellipsoid;
}

QJsonArray destination(double lat, double lon, double bearing, double metres) {
    double y, x;
    geod_direct(&wgs84(), lat, lon, bearing, metres, &y, &x, nullptr);
    if (!qIsFinite(x) || !qIsFinite(y) || qAbs(x - lon) > 180.0) return {};
    return {x, y};
}

QJsonArray circle(double lat, double lon, double km) {
    QJsonArray ring;
    for (int i = 0; i < 72; ++i) {
        const auto p = destination(lat, lon, 90.0 - i * 5.0, km * 1000.0);
        if (p.isEmpty()) return {};
        ring.append(p);
    }
    ring.append(ring.first());
    return ring;
}

// Local azimuthal equidistant coordinates in metres. Densify each WGS84
// geodesic before buffering so long legs do not become projected chords.
// GEOS merges overlaps and keeps the holes of closed / crossing routes.
QJsonObject corridorGeometry(const QVector<Coord> &points, double halfWidth) {
    if (points.size() < 2 || halfWidth <= 0 || halfWidth > 500000) return {};
    double south = 90, north = -90, west = 180, east = -180;
    for (const auto &p : points) {
        south = qMin(south, p.lat); north = qMax(north, p.lat);
        west = qMin(west, p.lon); east = qMax(east, p.lon);
    }
    if (east - west >= 180) return {};
    const double lat = (north + south) / 2, lon = (west + east) / 2;
    OGRLineString line;
    auto add = [&](double y, double x) {
        double distance, azimuth;
        geod_inverse(&wgs84(), lat, lon, y, x, &distance, &azimuth, nullptr);
        // Bound distortion and work on malformed or non-local descriptions.
        if (!qIsFinite(distance) || distance + halfWidth > 600000 || line.getNumPoints() >= 2048)
            return false;
        const double angle = qDegreesToRadians(azimuth);
        line.addPoint(distance * qSin(angle), distance * qCos(angle));
        return true;
    };
    if (!add(points.first().lat, points.first().lon)) return {};
    for (int i = 1; i < points.size(); ++i) {
        const auto &a = points[i - 1], &b = points[i];
        double length, bearing;
        geod_inverse(&wgs84(), a.lat, a.lon, b.lat, b.lon, &length, &bearing, nullptr);
        if (length < 0.01) continue;
        const int steps = qCeil(length / 10000.0);
        for (int j = 1; j < steps; ++j) {
            double y, x;
            geod_direct(&wgs84(), a.lat, a.lon, bearing, length * j / steps, &y, &x, nullptr);
            if (!add(y, x)) return {};
        }
        if (!add(b.lat, b.lon)) return {};
    }
    if (line.getNumPoints() < 2) return {};
    std::unique_ptr<OGRGeometry> band(line.Buffer(halfWidth, 24));
    if (!band || band->IsEmpty() || band->getGeometryType() != wkbPolygon || !band->IsValid())
        return {};
    const auto *polygon = band->toPolygon();
    QJsonArray rings;
    for (int i = -1; i < polygon->getNumInteriorRings(); ++i) {
        const auto *r = i < 0 ? polygon->getExteriorRing() : polygon->getInteriorRing(i);
        QJsonArray ring;
        for (int j = 0; j < r->getNumPoints(); ++j) {
            const double x = r->getX(j), y = r->getY(j);
            const auto p = destination(lat, lon, qRadiansToDegrees(qAtan2(x, y)), std::hypot(x, y));
            if (p.isEmpty()) return {};
            ring.append(p);
        }
        rings.append(ring);
    }
    return {{"type", "Polygon"}, {"coordinates", rings}};
}

// Only accept a contiguous coordinate list belonging to this line. Repeated
// translations may describe the same route, but never concatenate them.
QJsonObject parseCorridor(const QString &text) {
    static const QRegularExpression header(QStringLiteral(
        R"((?<![\w.,+-])(\d+(?:[.,]\d+)?)\s*(NM|KM|M)\s+(?:ON\s+)?EITHER\s+SIDE\s+OF\s+(?:(?:A|THE)\s+)?(?:STRAIGHT\s+)?LINE(?:\s+CONNECTING)?(?:\s+THE)?(?:\s+(?:FLW|FOLLOWING))?(?:\s+POINTS?)?(?:\s+OF\s+COORD(?:INATES)?)?\s*:?\s*)"),
        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression vertex(QStringLiteral(
        R"((\d{4}(?:\d{2})?[NS]\s*\d{5}(?:\d{2})?[EW])\b)"),
        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression separator(QStringLiteral(R"(\s*[-,]?\s*)"));
    static const QRegularExpression more(QStringLiteral(R"(^\s*[-,\d])"));
    auto matches = header.globalMatch(text);
    QString first;
    QVector<Coord> points;
    double width = 0;
    while (matches.hasNext()) {
        const auto m = matches.next();
        const auto unit = m.captured(2).toUpper();
        const double metres = m.captured(1).replace(',', '.').toDouble()
            * (unit == "NM" ? 1852.0 : unit == "KM" ? 1000.0 : 1.0);
        qsizetype pos = m.capturedEnd();
        QVector<Coord> route;
        QString signature;
        while (true) {
            const auto v = vertex.match(text, pos, QRegularExpression::NormalMatch,
                                        QRegularExpression::AnchorAtOffsetMatchOption);
            if (!v.hasMatch()) break;
            const auto p = coord(v.captured(1));
            if (!p.ok || route.size() >= 256) return {};
            route.append(p);
            signature += v.captured(1).simplified().remove(' ').toUpper();
            pos = v.capturedEnd();
            const auto next = separator.match(text, pos).capturedEnd();
            if (next == pos || !vertex.match(text, next, QRegularExpression::NormalMatch,
                                             QRegularExpression::AnchorAtOffsetMatchOption).hasMatch())
                break;
            pos = next;
        }
        if (route.size() < 2 || more.match(text.mid(pos)).hasMatch()) return {};
        if (!first.isEmpty() && (first != signature || width != metres)) return {};
        first = signature;
        points = route;
        width = metres;
    }
    return corridorGeometry(points, width);
}
struct GeoPoint { double lon=0.0, lat=0.0; };

bool toGeoPoint(const QJsonValue &value, GeoPoint &point) {
    const QJsonArray coordinate = value.toArray();
    if (coordinate.size() < 2) return false;
    point = {coordinate.at(0).toDouble(), coordinate.at(1).toDouble()};
    return qIsFinite(point.lon) && qIsFinite(point.lat)
        && point.lon >= -180.0 && point.lon <= 180.0
        && point.lat >= -90.0 && point.lat <= 90.0;
}

bool samePoint(const GeoPoint &a, const GeoPoint &b) {
    return qAbs(a.lon-b.lon) < 1e-9 && qAbs(a.lat-b.lat) < 1e-9;
}

QJsonArray ringWithOrientation(QJsonArray ring, bool counterClockwise) {
    if (ring.size() < 4) return {};
    double twiceArea = 0.0;
    for (int i = 0; i + 1 < ring.size(); ++i) {
        GeoPoint a, b;
        if (!toGeoPoint(ring.at(i), a) || !toGeoPoint(ring.at(i + 1), b)) return {};
        twiceArea += a.lon * b.lat - b.lon * a.lat;
    }
    if (!qIsFinite(twiceArea) || qAbs(twiceArea) < 1e-12) return {};
    if ((twiceArea > 0.0) != counterClockwise) {
        QJsonArray reversed;
        for (int i = ring.size() - 2; i >= 0; --i) reversed.append(ring.at(i));
        reversed.append(reversed.first());
        return reversed;
    }
    return ring;
}

QJsonArray closedValidRing(QJsonArray ring) {
    if (ring.size() < 3) return {};
    QJsonArray compact;
    GeoPoint previous;
    bool hasPrevious = false;
    for (const QJsonValue &value : ring) {
        GeoPoint point;
        if (!toGeoPoint(value, point)) return {};
        if (hasPrevious && samePoint(previous, point)) continue;
        compact.append(value);
        previous = point;
        hasPrevious = true;
    }
    if (compact.size() < 3) return {};
    GeoPoint first, last;
    if (!toGeoPoint(compact.first(), first) || !toGeoPoint(compact.last(), last)) return {};
    if (!samePoint(first, last)) compact.append(compact.first());
    if (compact.size() < 4) return {};

    // Reject collapsed rings (all-collinear points) before they reach MapLibre
    // or the SVG fallback, where they can appear as stray spikes/line fragments.
    double twiceArea = 0.0;
    for (int i = 0; i + 1 < compact.size(); ++i) {
        GeoPoint a, b;
        if (!toGeoPoint(compact.at(i), a) || !toGeoPoint(compact.at(i + 1), b)) return {};
        twiceArea += a.lon * b.lat - b.lon * a.lat;
    }
    if (!qIsFinite(twiceArea) || qAbs(twiceArea) < 1e-12) return {};
    return compact;
}

double orientation(const GeoPoint &a, const GeoPoint &b, const GeoPoint &c) {
    return (b.lon-a.lon)*(c.lat-a.lat)-(b.lat-a.lat)*(c.lon-a.lon);
}

bool onSegment(const GeoPoint &a, const GeoPoint &b, const GeoPoint &p) {
    return p.lon >= qMin(a.lon,b.lon)-1e-10 && p.lon <= qMax(a.lon,b.lon)+1e-10
        && p.lat >= qMin(a.lat,b.lat)-1e-10 && p.lat <= qMax(a.lat,b.lat)+1e-10;
}

bool segmentsIntersect(const GeoPoint &a, const GeoPoint &b, const GeoPoint &c, const GeoPoint &d) {
    const double abC=orientation(a,b,c), abD=orientation(a,b,d);
    const double cdA=orientation(c,d,a), cdB=orientation(c,d,b);
    const auto opposite=[](double left,double right) { return (left>1e-10&&right< -1e-10)||(left< -1e-10&&right>1e-10); };
    if (opposite(abC,abD) && opposite(cdA,cdB)) return true;
    if (qAbs(abC)<=1e-10 && onSegment(a,b,c)) return true;
    if (qAbs(abD)<=1e-10 && onSegment(a,b,d)) return true;
    if (qAbs(cdA)<=1e-10 && onSegment(c,d,a)) return true;
    if (qAbs(cdB)<=1e-10 && onSegment(c,d,b)) return true;
    return false;
}

bool ringSelfIntersects(const QJsonArray &ring) {
    if (ring.size() < 4) return true;
    QVector<GeoPoint> points;
    points.reserve(ring.size());
    for (const QJsonValue &value : ring) {
        GeoPoint point;
        if (!toGeoPoint(value, point)) return true;
        points.append(point);
    }
    const int segmentCount=points.size()-1;
    for (int i=0;i<segmentCount;++i) {
        for (int j=i+1;j<segmentCount;++j) {
            if (j==i+1 || (i==0 && j==segmentCount-1)) continue;
            if (segmentsIntersect(points.at(i),points.at(i+1),points.at(j),points.at(j+1))) return true;
        }
    }
    return false;
}

bool pointInRing(const GeoPoint &point, const QJsonArray &ring) {
    bool inside=false;
    if (ring.size() < 4) return false;
    for (int i=0,j=ring.size()-2;i<ring.size()-1;j=i++) {
        GeoPoint a,b;
        if (!toGeoPoint(ring.at(i),a) || !toGeoPoint(ring.at(j),b)) return false;
        const bool crosses=(a.lat>point.lat)!=(b.lat>point.lat)
            && point.lon < (b.lon-a.lon)*(point.lat-a.lat)/(b.lat-a.lat+1e-30)+a.lon;
        if (crosses) inside=!inside;
    }
    return inside;
}

QJsonObject sanitiseRawAreaGeometry(const QJsonObject &geometry) {
    const QString type=geometry.value("type").toString();
    if (type != QStringLiteral("Polygon") && type != QStringLiteral("MultiPolygon")) return geometry;
    QJsonArray sourcePolygons;
    if (type == QStringLiteral("Polygon")) {
        // Append the complete coordinates value as one polygon element.
        // Avoid nested QJsonArray initializer-list conversion: on the Windows
        // Qt/MSVC build it was interpreted as an array of coordinate entries,
        // so each [lon,lat] pair was mistaken for a ring and rejected.
        sourcePolygons.append(geometry.value("coordinates"));
    } else {
        sourcePolygons = geometry.value("coordinates").toArray();
    }
    QJsonArray outputPolygons;
    for (int polygonIndex = 0; polygonIndex < sourcePolygons.size(); ++polygonIndex) {
        const QJsonArray sourceRings=sourcePolygons.at(polygonIndex).toArray();
        if (sourceRings.isEmpty()) {
            return {};
        }
        QJsonArray rings;
        for (int ringIndex = 0; ringIndex < sourceRings.size(); ++ringIndex) {
            const QJsonArray rawRing = sourceRings.at(ringIndex).toArray();
            const QJsonArray closedRing=closedValidRing(rawRing);
            const QJsonArray ring=ringWithOrientation(closedRing, ringIndex == 0);
            if (ring.isEmpty()) {
                return {};
            }
            if (ringSelfIntersects(ring)) {
                return {};
            }
            rings.append(ring);
        }
        GeoPoint outerPoint;
        const QJsonArray outerRing = rings.first().toArray();
        if (!toGeoPoint(outerRing.first(), outerPoint)) {
            return {};
        }
        bool independentRings=false;
        for (int i=1;i<rings.size();++i) {
            GeoPoint innerPoint;
            if (!toGeoPoint(rings.at(i).toArray().first(), innerPoint)) {
                return {};
            }
            if (!pointInRing(innerPoint, outerRing)) { independentRings=true; break; }
        }
        if (independentRings) {
            for (const QJsonValue &ringValue : rings) {
                QJsonArray polygon;
                polygon.append(ringWithOrientation(ringValue.toArray(), true));
                outputPolygons.append(polygon);
            }
        } else {
            outputPolygons.append(rings);
        }
    }
    if (outputPolygons.isEmpty()) {
        return {};
    }
    return outputPolygons.size()==1
        ? QJsonObject{{"type", "Polygon"}, {"coordinates", outputPolygons.first().toArray()}}
        : QJsonObject{{"type", "MultiPolygon"}, {"coordinates", outputPolygons}};
}

QString ringSignature(const QJsonArray &ring) {
    QStringList parts;
    parts.reserve(ring.size());
    for (const QJsonValue &value : ring) {
        const QJsonArray point = value.toArray();
        if (point.size() < 2) return {};
        parts.append(QString::number(point.at(0).toDouble(), 'f', 8)
                     + QLatin1Char(',')
                     + QString::number(point.at(1).toDouble(), 'f', 8));
    }
    return parts.join(QLatin1Char('|'));
}

void appendUniquePolygon(QJsonArray &polygons, QSet<QString> &seen, QJsonArray ring) {
    ring=closedValidRing(ring);
    if (ring.isEmpty() || ringSelfIntersects(ring)) return;
    const QString signature = ringSignature(ring);
    if (signature.isEmpty() || seen.contains(signature)) return;
    seen.insert(signature);
    QJsonArray polygon;
    polygon.append(ring);
    polygons.append(polygon);
}

QJsonArray explicitRestrictionPolygons(const QString &text) {
    QJsonArray polygons;
    QSet<QString> seen;
    static const QRegularExpression coordinate(
        QStringLiteral("\\d{4,6}[NS]\\s*\\d{5,7}[EW]"),
        QRegularExpression::CaseInsensitiveOption);
    // An AREA stops before the next enumerated area/circle, F)/G), or a repeated
    // AIRSPACE heading. This prevents circle centres from becoming polygon vertices.
    static const QRegularExpression areaBlock(
        QStringLiteral("\\bAREA\\s*:\\s*([\\s\\S]*?)(?=(?:\\r?\\n\\s*\\d+\\.\\s*(?:(?:WI\\s+)?CIRCLE|AREA)\\b)|(?:\\r?\\n\\s*[FG]\\))|(?:\\r?\\n\\s*AIRSPACE\\s+CLSD\\b)|$)"),
        QRegularExpression::CaseInsensitiveOption);
    auto areas = areaBlock.globalMatch(text);
    while (areas.hasNext()) {
        const QString candidate = areas.next().captured(1);
        QJsonArray ring;
        auto coordinates = coordinate.globalMatch(candidate);
        while (coordinates.hasNext()) {
            const Coord parsed = coord(coordinates.next().captured());
            if (parsed.ok) ring.append(QJsonArray{parsed.lon, parsed.lat});
        }
        appendUniquePolygon(polygons, seen, ring);
    }

    // A NOTAM may define several circles after an AREA. Every explicit circle is
    // independently rendered; Q-line radius remains only search metadata.
    static const QRegularExpression circleBlock(
        QStringLiteral("(?:\\bWI\\s+)?(?:CIRCLE\\s+)?RADIUS\\s*[-:]?\\s*(\\d+(?:[.,]\\d+)?)\\s*(NM|KM|M)\\s+(?:CENT(?:RE|ER)(?:\\s+OF)?|OF|AROUND)\\s+(\\d{4,6}[NS]\\s*\\d{5,7}[EW])|\\b(?:WI|WITHIN)\\s+(\\d+(?:[.,]\\d+)?)\\s*(NM|KM|M)\\s+(?:OF|FROM|CENT(?:RE|ER)\\s+OF)\\s+(\\d{4,6}[NS]\\s*\\d{5,7}[EW])"),
        QRegularExpression::CaseInsensitiveOption);
    auto circles = circleBlock.globalMatch(text);
    while (circles.hasNext()) {
        const QRegularExpressionMatch match = circles.next();
        const bool radiusFirst = !match.captured(1).isEmpty();
        QString radiusText = radiusFirst ? match.captured(1) : match.captured(4);
        radiusText.replace(QLatin1Char(','), QLatin1Char('.'));
        const QString unit = (radiusFirst ? match.captured(2) : match.captured(5)).toUpper();
        const Coord centre = coord(radiusFirst ? match.captured(3) : match.captured(6));
        double kilometres = radiusText.toDouble();
        if (unit == QStringLiteral("NM")) kilometres *= 1.852;
        else if (unit == QStringLiteral("M")) kilometres /= 1000.0;
        if (centre.ok && kilometres > 0.0 && kilometres <= 500.0)
            appendUniquePolygon(polygons, seen, circle(centre.lat, centre.lon, kilometres));
    }
    return polygons;
}
}
QVariantMap NotamGeometryEngine::conservativeUpperPlane(double minTerrainMeters,
                                                                      double maxTerrainMeters,
                                                                      double totalRestrictionHeightMeters) {
    QVariantMap out;
    out["status"] = "INVALID_TERRAIN_OR_HEIGHT";
    out["valid"] = false;
    if (!qIsFinite(minTerrainMeters) || !qIsFinite(maxTerrainMeters) ||
        !qIsFinite(totalRestrictionHeightMeters) ||
        maxTerrainMeters < minTerrainMeters || totalRestrictionHeightMeters < 0.0) {
        return out;
    }

    // The restriction top is a constant horizontal plane. Terrain variation
    // must not raise or tilt the NOTAM ceiling; the caller supplies the source
    // NOTAM height in metres in a consistent vertical reference.
    const double upperPlane = minTerrainMeters + totalRestrictionHeightMeters;
    out["minimumTerrainMeters"] = minTerrainMeters;
    out["maximumTerrainMeters"] = maxTerrainMeters;
    out["sourceUpperPlaneMeters"] = upperPlane;
    out["upperPlaneMeters"] = upperPlane;
    out["adjustedToTerrainPeak"] = false;
    out["valid"] = true;
    out["status"] = "FLAT_SOURCE_HEIGHT_PLANE";
    return out;
}

QVariantMap NotamGeometryEngine::normalize(const QVariantMap &source) {
    QVariantMap out=source;
    QString text=source.value("originalText").toString()+"\n"+source.value("text").toString();
    // Some NOTAM providers and imported fixtures encode line breaks as literal
    // backslash sequences. Normalize those before section/item parsing so
    // repeated AS FLW blocks and numbered areas are recognized consistently.
    text.replace(QStringLiteral("\\r\\n"), QStringLiteral("\n"));
    text.replace(QStringLiteral("\\n"), QStringLiteral("\n"));
    text.replace(QStringLiteral("\\r"), QStringLiteral("\n"));
    out[QStringLiteral("activationSchedule")] = activationSchedule(text);
    QString lower=source.value("lowerLimitRaw").toString().trimmed(),upper=source.value("upperLimitRaw").toString().trimmed();
    // Keep structured limits authoritative. A formatted NOTAM may put both
    // items on one line, including the closing parenthesis of the message.
    if (lower.isEmpty() || upper.isEmpty()) {
        static const QRegularExpression limits(QStringLiteral(
            R"((?:^|[\r\n])[ \t]*F\)[ \t]*([^\r\n]*?)(?:[ \t]*(?:\r?\n[ \t]*)?G\)[ \t]*([^\r\n]*))?(?=[\r\n]|$))"),
            QRegularExpression::CaseInsensitiveOption);
        static const QRegularExpression upperOnly(QStringLiteral(
            R"((?:^|[\r\n])[ \t]*G\)[ \t]*([^\r\n]+))"), QRegularExpression::CaseInsensitiveOption);
        const auto fields = limits.match(text);
        if (lower.isEmpty()) lower = fields.captured(1).trimmed();
        if (upper.isEmpty()) {
            upper = fields.hasCaptured(2) ? fields.captured(2).trimmed()
                                          : upperOnly.match(text).captured(1).trimmed();
            if (upper.endsWith(')')) upper.chop(1);
            upper = upper.trimmed();
        }
    }
    // UNKNOWN placeholders are missing values, not altitude limits.
    if (lower.compare("UNKNOWN", Qt::CaseInsensitive)==0) lower.clear();
    if (upper.compare("UNKNOWN", Qt::CaseInsensitive)==0) upper.clear();
    if (lower.isEmpty() || upper.isEmpty()) {
        static const QRegularExpression range(QStringLiteral(
            R"(\bFROM\s+(FL\s*\d{2,3}|\d+(?:[.,]\d+)?\s*(?:FT|M)(?:\s*(?:AGL|AMSL|MSL))?|GND|SFC)\s+(?:UP\s+TO|TO)\s+(FL\s*\d{2,3}|\d+(?:[.,]\d+)?\s*(?:FT|M)(?:\s*(?:AGL|AMSL|MSL))?)\b)"),
            QRegularExpression::CaseInsensitiveOption);
        const auto match = range.match(text);
        if (match.hasMatch()) {
            if (lower.isEmpty()) lower=match.captured(1).trimmed();
            if (upper.isEmpty()) upper=match.captured(2).trimmed();
        }
    }
    double lo=0,hi=0;QString ld,hd;const bool lowerParsed=alt(lower,lo,ld);
    const bool upperParsed=alt(upper,hi,hd);
    // Only ground-referenced AGL and mean-sea-level bounds can validate
    // an operational vertical restriction here. FL is pressure-referenced and
    // remains visual-only even when both limits are flight levels.
    const bool vok=lowerParsed&&upperParsed&&hi>lo&&ld==hd
        &&(ld==QStringLiteral("AGL")||ld==QStringLiteral("AMSL"));
    // Rendering and operational validation are deliberately separate.
    // Flight levels are pressure altitudes: they may be shown as a clearly
    // marked visual volume, but must not satisfy the canonical safety datum check.
    const bool sameDisplayDatum=lowerParsed&&upperParsed&&hi>lo&&ld==hd
        &&(ld==QStringLiteral("AGL")||ld==QStringLiteral("AMSL")||ld==QStringLiteral("FL"));
    const bool groundToFlightLevel=lowerParsed&&upperParsed&&hi>lo
        &&ld==QStringLiteral("AGL")&&qAbs(lo)<0.001&&hd==QStringLiteral("FL");
    const bool groundToAmsl=lowerParsed&&upperParsed&&hi>lo
        &&ld==QStringLiteral("AGL")&&qAbs(lo)<0.001&&hd==QStringLiteral("AMSL");
    const bool groundToUnreferencedHeight=lowerParsed&&upperParsed&&hi>lo
        &&ld==QStringLiteral("AGL")&&qAbs(lo)<0.001&&hd==QStringLiteral("UNSPECIFIED");
    // An elevated AGL floor can be drawn below a nominal FL/AMSL ceiling.
    // These are separate references, never a validated planning interval.
    const bool elevatedAgl=lowerParsed && upperParsed && lo>0 && hi>lo
        && ld=="AGL" && (hd=="FL" || hd=="AMSL");
    const bool unspecifiedToFl=lowerParsed && upperParsed && hi>lo
        && ld=="UNSPECIFIED" && hd=="FL";
    const bool verticalDisplayEligible=unspecifiedToFl||sameDisplayDatum||groundToFlightLevel||groundToAmsl
        ||groundToUnreferencedHeight||elevatedAgl;
    QString verticalDisplayMode=QStringLiteral("UNRESOLVED");
    if (vok) verticalDisplayMode=ld;
    else if (groundToFlightLevel) verticalDisplayMode="GROUND_TO_FL_VISUAL_ONLY";
    else if (groundToAmsl) verticalDisplayMode="GROUND_TO_AMSL_VISUAL_ONLY";
    else if (groundToUnreferencedHeight) verticalDisplayMode="GROUND_TO_UNREFERENCED_HEIGHT_VISUAL_ONLY";
    else if (unspecifiedToFl) verticalDisplayMode="UNSPECIFIED_TO_FL_VISUAL_ONLY";
    else if (elevatedAgl) verticalDisplayMode="AGL_TO_"+hd+"_VISUAL_ONLY";
    else if (sameDisplayDatum && ld=="FL") verticalDisplayMode="FL_BAND_VISUAL_ONLY";
    out["lowerLimitRaw"]=lower;out["upperLimitRaw"]=upper;out["lowerMeters"]=lo;out["upperMeters"]=hi;
    out["lowerDatum"]=ld;out["upperDatum"]=hd;
    QJsonObject g;const QString raw=source.value("geometryJson").toString();
    QJsonParseError parseError;
    auto gd=QJsonDocument::fromJson(raw.toUtf8(), &parseError);
    if(gd.isObject())g=gd.object();
    const QString sourceGeometryType = g.value("type").toString();
    const bool sourceAreaGeometry = sourceGeometryType == QStringLiteral("Polygon")
        || sourceGeometryType == QStringLiteral("MultiPolygon");
    // Shape qualifiers take precedence over generic AREA coordinate lists.
    // Unknown FIR/border segments cannot be replaced by straight chords.
    static const QRegularExpression boundary(QStringLiteral(
        R"(\b(?:BORDER|FRONTIER|FIR\s+(?:BDRY|BOUNDARY)|(?:EXC|EXCEPT|EXCLUDING|EXCL)\s+(?:[A-Z]+\s+){0,4}FIR)\b)"),
        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression corridor(QStringLiteral(R"(\bEITHER\s+SIDE\b)"),
                                              QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression centred(QStringLiteral(
        R"(\bCIRCLE\s+CENT(?:ER|R)ED\s+ON\s+(?:POINT\s+OF\s+COORD\s*:?\s*)?(\d{4,6}[NS]\s*\d{5,7}[EW])\s+WITH\s+(\d+(?:[.,]\d+)?)\s*(NM|KM|M)\s+RADIUS\b)"),
        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression radiusFirst(QStringLiteral(
        R"(\b(?:WI|WITHIN)\s+(\d+(?:[.,]\d+)?)\s*(NM|KM|M)\s+RADIUS\s+CENT(?:ER|R)ED\s+ON\s+(\d{4,6}[NS]\s*\d{5,7}[EW])\b)"),
        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression position(QStringLiteral(R"(\d{4,6}[NS]\s*\d{5,7}[EW](?!\d))"),
                                             QRegularExpression::CaseInsensitiveOption);
    const bool needsBoundary = !sourceAreaGeometry && boundary.match(text).hasMatch()
        && position.match(text).hasMatch();
    const bool isCorridor = !sourceAreaGeometry && corridor.match(text).hasMatch();
    QString unresolved;
    const bool parseAreas = !sourceAreaGeometry && !needsBoundary && !isCorridor;
    bool compoundParsed = false;
    if (needsBoundary) {
        g = {};
        unresolved = QStringLiteral("BOUNDARY_DATA_REQUIRED");
    } else if (isCorridor) {
        g = parseCorridor(text);
    }
    if (parseAreas) {
        text.replace(centred, QStringLiteral("CIRCLE RADIUS \\2\\3 CENTRE \\1"));
        text.replace(radiusFirst, QStringLiteral("CIRCLE RADIUS \\1\\2 CENTRE \\3"));
        static const QRegularExpression sectionRe(QStringLiteral("AS\\s+FLW\\s*:\\s*([\\s\\S]*?)(?=\\bF\\)|\\bG\\)|$)"),QRegularExpression::CaseInsensitiveOption);
        static const QRegularExpression itemRe(QStringLiteral("(?:^|\\n)\\s*\\d+\\.\\s*([\\s\\S]*?)(?=(?:\\n\\s*\\d+\\.)|$)"));
        static const QRegularExpression coordinateRe(QStringLiteral("\\d{4,6}[NS]\\s*\\d{5,7}[EW]"),QRegularExpression::CaseInsensitiveOption);
        static const QRegularExpression circleRe(QStringLiteral("RADIUS\\s*(\\d+(?:[.,]\\d+)?)\\s*(NM|KM|M)\\s+CENT(?:RE|ER)\\s+(\\d{4,6}[NS]\\s*\\d{5,7}[EW])"),QRegularExpression::CaseInsensitiveOption);
        QJsonArray polygons;
        QSet<QString> seenRings;
        auto sections=sectionRe.globalMatch(text);
        bool allItemsValid=true;
        int itemCount=0;
        while(sections.hasNext()&&allItemsValid){
            const QString section=sections.next().captured(1);
            auto items=itemRe.globalMatch(section);
            while(items.hasNext()){
                const QString item=items.next().captured(1);
                QJsonArray ring;
                const auto circleMatch=circleRe.match(item);
                if(circleMatch.hasMatch()){
                    QString radiusText=circleMatch.captured(1);radiusText.replace(',','.');
                    double radiusKm=radiusText.toDouble();
                    const QString unit=circleMatch.captured(2).toUpper();
                    if(unit=="NM")radiusKm*=1.852;else if(unit=="M")radiusKm/=1000.0;
                    const Coord centre=coord(circleMatch.captured(3));
                    if(!centre.ok||radiusKm<=0||radiusKm>500){allItemsValid=false;break;}
                    ring=circle(centre.lat,centre.lon,radiusKm);
                }else{
                    auto coordinates=coordinateRe.globalMatch(item);
                    while(coordinates.hasNext()){
                        const Coord point=coord(coordinates.next().captured());
                        if(point.ok)ring.append(QJsonArray{point.lon,point.lat});
                    }
                    if(ring.size()<3){allItemsValid=false;break;}
                    if(ring.first()!=ring.last())ring.append(ring.first());
                }
                // Repeated NOTAM text must not duplicate an area or circle.
                QJsonArray ringKeyArray;
                ringKeyArray.append(ring);
                const QString ringKey=QString::fromUtf8(QJsonDocument(ringKeyArray).toJson(QJsonDocument::Compact));
                if(seenRings.contains(ringKey)) continue;
                seenRings.insert(ringKey);
                QJsonArray polygon;
                polygon.append(ring);
                polygons.append(polygon);
                ++itemCount;
            }
        }
        if(allItemsValid&&itemCount>=2&&polygons.size()==itemCount){
            g=QJsonObject{{"type","MultiPolygon"},{"coordinates",polygons}};
            compoundParsed=true;
        }
    }
    if (parseAreas && !compoundParsed) {
        // A supplied Polygon/MultiPolygon is the authoritative horizontal
        // geometry. Never replace it with a text-derived approximation: the
        // formatted NOTAM text may use rounded coordinates or a different
        // representation. Invalid source areas remain fail-closed below.
        const QJsonArray textualPolygons = explicitRestrictionPolygons(text);
        if (!textualPolygons.isEmpty()) {
            g = textualPolygons.size() == 1
                ? QJsonObject{{"type", "Polygon"}, {"coordinates", textualPolygons.first()}}
                : QJsonObject{{"type", "MultiPolygon"}, {"coordinates", textualPolygons}};
            compoundParsed = true;
        }
    }
    if (parseAreas && !compoundParsed) {
        static const QRegularExpression area(QStringLiteral("(?:AIRSPACE\\s+CLSD\\s+WI\\s+AREA|AREA|DEFINED\\s+BY)\\s*:?([\\s\\S]*?)(?=\\bF\\)|\\bG\\)|$)"),QRegularExpression::CaseInsensitiveOption);
        auto am=area.match(text);QString candidate=am.hasMatch()?am.captured(1):QString();
        static const QRegularExpression cr(QStringLiteral("\\d{4,6}[NS]\\s*\\d{5,7}[EW]"),QRegularExpression::CaseInsensitiveOption);
        QJsonArray ring;auto it=cr.globalMatch(candidate);
        while(it.hasNext()){auto c=coord(it.next().captured());if(c.ok)ring.append(QJsonArray{c.lon,c.lat});}
        if(ring.size()>=3){
            if(ring.first()!=ring.last())ring.append(ring.first());
            QJsonArray polygonCoordinates;
            polygonCoordinates.append(ring);
            g=QJsonObject{{"type","Polygon"},{"coordinates",polygonCoordinates}};
        }
        else {
            // Only explicit radius wording builds a circle; the Q-line radius is search metadata.
            static const QRegularExpression rr(QStringLiteral("(?:CIRCLE\\s+)?RADIUS\\s*[-:]?\\s*(\\d+(?:[.,]\\d+)?)\\s*(NM|KM|M)\\s+(?:CENT(?:RE|ER)|OF|AROUND)\\s+(\\d{4,6}[NS]\\s*\\d{5,7}[EW])|(?:WITHIN|WI)\\s+(\\d+(?:[.,]\\d+)?)\\s*(NM|KM|M)\\s+(?:OF|FROM|CENT(?:RE|ER)\\s+OF)\\s+(\\d{4,6}[NS]\\s*\\d{5,7}[EW])"),QRegularExpression::CaseInsensitiveOption);
            auto rm=rr.match(text);if(rm.hasMatch()){
                bool first=!rm.captured(1).isEmpty();QString n=(first?rm.captured(1):rm.captured(4));n.replace(',','.');QString unit=(first?rm.captured(2):rm.captured(5)).toUpper();
                auto c=coord(first?rm.captured(3):rm.captured(6));double km=n.toDouble();if(unit=="NM")km*=1.852;else if(unit=="M")km/=1000;
                if(c.ok&&km>0&&km<=500){
                    QJsonArray polygonCoordinates;
                    polygonCoordinates.append(circle(c.lat,c.lon,km));
                    g=QJsonObject{{"type","Polygon"},{"coordinates",polygonCoordinates}};
                }
            }
        }
    }
    // Publish the sanitized geometry: independent rings become a
    // MultiPolygon, while self-intersecting or degenerate areas remain
    // excluded from display and planning. This keeps map geometry consistent
    // with the canonical topology normalization contract.
    g = sanitiseRawAreaGeometry(g);
    const QString type = g.value("type").toString();
    const bool areaGeometry = type == QStringLiteral("Polygon")
        || type == QStringLiteral("MultiPolygon");
    const bool displayGeometry = areaGeometry || type == QStringLiteral("Point")
        || type == QStringLiteral("MultiPoint") || type == QStringLiteral("LineString")
        || type == QStringLiteral("MultiLineString");
    out["geometryJson"] = displayGeometry
        ? QString::fromUtf8(QJsonDocument(g).toJson(QJsonDocument::Compact)) : QString();
    out["geometryType"] = displayGeometry ? type : QString();
    if (isCorridor && !needsBoundary && !areaGeometry) unresolved = QStringLiteral("CORRIDOR_UNRESOLVED");
    // A projected buffer is for the map only. Never certify it for flight planning.
    const bool validated = areaGeometry && vok && !isCorridor;
    out["geometryAvailable"] = displayGeometry;
    out["geometryValidated"] = validated;
    out["restrictionGeometryStatus"] = areaGeometry
        ? (vok ? "VALIDATED" : "MISSING_OR_INCOMPATIBLE_VERTICAL_BOUNDS")
        : (sourceAreaGeometry ? "DISPLAY_ONLY_INVALID_TOPOLOGY"
                              : (displayGeometry ? "DISPLAY_ONLY_NON_AREA_GEOMETRY"
                                                  : "MISSING_HORIZONTAL_BOUNDS"));
    if (!unresolved.isEmpty()) out["restrictionGeometryStatus"] = unresolved;
    else if (isCorridor) out["restrictionGeometryStatus"] = "DISPLAY_ONLY_CORRIDOR";
    out["altitudeReference"] = vok ? ld : "UNKNOWN";
    out["verticalDisplayEligible"] = verticalDisplayEligible && areaGeometry;
    out["verticalDisplayOnly"] = verticalDisplayEligible && !vok;
    out["verticalDisplayMode"] = verticalDisplayMode;

    // Canonical interpretation contract shared by map and planning consumers.
    // The map-facing geometryJson remains unchanged; planning receives typed
    // components so it never reparses JSON geometry at the HMI boundary.
    const QString semanticText = text.toUpper();
    const bool explicitlyProhibited =
        semanticText.contains(QRegularExpression(QStringLiteral("\\bAIRSPACE\\s+(?:CLSD|CLOSED)\\b")))
        || semanticText.contains(QRegularExpression(QStringLiteral("\\bPROHIBITED\\s+AREA\\b")))
        || semanticText.contains(QRegularExpression(QStringLiteral("\\bAREA\\s+PROHIBITED\\b")));
    const bool explicitlyConditional =
        semanticText.contains(QRegularExpression(QStringLiteral("\\bRESTRICTED\\s+AREA\\b")))
        || semanticText.contains(QRegularExpression(QStringLiteral("\\bDANGER\\s+AREA\\b")))
        || semanticText.contains(QRegularExpression(QStringLiteral("\\bTEMPORARY\\s+RESERVED\\b")));

    QString restrictionClass = QStringLiteral("AMBIGUOUS");
    QString interpretationEvidence = QStringLiteral("NO_EXPLICIT_RESTRICTION_SEMANTICS");
    if (explicitlyProhibited) {
        restrictionClass = QStringLiteral("PROHIBITED");
        interpretationEvidence = QStringLiteral("EXPLICIT_CLOSURE_OR_PROHIBITION_TEXT");
    } else if (explicitlyConditional) {
        restrictionClass = QStringLiteral("CONDITIONAL");
        interpretationEvidence = QStringLiteral("CONDITIONAL_AIRSPACE_CLASS_REQUIRES_RULE_EVALUATION");
    } else if (!areaGeometry && unresolved.isEmpty()) {
        restrictionClass = QStringLiteral("DISPLAY_ONLY");
        interpretationEvidence = QStringLiteral("NON_AREA_GEOMETRY_WITHOUT_EXPLICIT_CLOSURE");
    }

    const QString interpretationState = restrictionClass == QStringLiteral("DISPLAY_ONLY")
        ? QStringLiteral("CONFIRMED")
        : (validated && restrictionClass == QStringLiteral("PROHIBITED")
            ? QStringLiteral("CONFIRMED") : QStringLiteral("AMBIGUOUS"));
    out["notamInterpretationVersion"] = 1;
    out["restrictionClass"] = restrictionClass;
    out["interpretationState"] = interpretationState;
    out["interpretationEvidence"] = interpretationEvidence;
    out["geometryProvenance"] = sourceAreaGeometry
        ? QStringLiteral("SOURCE_GEOJSON")
        : isCorridor && areaGeometry ? QStringLiteral("TEXT_CORRIDOR")
        : areaGeometry ? QStringLiteral("TEXT_DERIVED") : QStringLiteral("SOURCE_DISPLAY_GEOMETRY");

    QVariantList planningComponents;
    if (areaGeometry && !isCorridor) {
        QJsonArray sourcePolygons;
        if (type == QStringLiteral("Polygon")) {
            // Preserve the complete Polygon coordinates array as one polygon.
            // This mirrors the sanitizer's explicit append and avoids the
            // Qt/MSVC nested initializer-list ambiguity.
            sourcePolygons.append(g.value(QStringLiteral("coordinates")));
        } else {
            sourcePolygons = g.value(QStringLiteral("coordinates")).toArray();
        }
        int componentIndex = 0;
        for (const QJsonValue &polygonValue : sourcePolygons) {
            const QJsonArray rings = polygonValue.toArray();
            if (rings.isEmpty()) continue;
            const QJsonArray outerRing = rings.first().toArray();
            QVariantList coordinates;
            for (const QJsonValue &coordinateValue : outerRing) {
                const QJsonArray coordinate = coordinateValue.toArray();
                if (coordinate.size() < 2) { coordinates.clear(); break; }
                coordinates.push_back(QVariantList{coordinate.at(0).toDouble(),
                                                    coordinate.at(1).toDouble()});
            }
            if (coordinates.size() < 4) continue;
            QVariantMap component;
            component["componentId"] = source.value("id").toString()
                + QStringLiteral("-COMP-") + QString::number(++componentIndex);
            component["geometryType"] = QStringLiteral("POLYGON");
            component["coordinates"] = coordinates;
            component["interiorRingCount"] = static_cast<int>(rings.size() - 1);
            component["geometryValidated"] = validated;
            component["restrictionGeometryStatus"] = out.value("restrictionGeometryStatus");
            component["restrictionClass"] = restrictionClass;
            component["interpretationState"] = interpretationState;
            component["interpretationEvidence"] = interpretationEvidence;
            component["geometryProvenance"] = out.value("geometryProvenance");
            component["lowerMeters"] = lo;
            component["upperMeters"] = hi;
            component["lowerDatum"] = ld;
            component["upperDatum"] = hd;
            planningComponents.push_back(component);
        }
    }
    out["planningComponents"] = planningComponents;
    return out;
}
