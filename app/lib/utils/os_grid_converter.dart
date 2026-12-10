import 'dart:math' as math;

class OsGridConverter {
  static const Map<String, String> _gridLetters = {
    'SV': '0,0',
    'SW': '1,0',
    'SX': '2,0',
    'SY': '3,0',
    'SZ': '4,0',
    'TV': '5,0',
    'SR': '1,1',
    'SS': '2,1',
    'ST': '3,1',
    'SU': '4,1',
    'TQ': '5,1',
    'TR': '6,1',
    'SM': '1,2',
    'SN': '2,2',
    'SO': '3,2',
    'SP': '4,2',
    'TL': '5,2',
    'TM': '6,2',
    'SH': '2,3',
    'SJ': '3,3',
    'SK': '4,3',
    'TF': '5,3',
    'TG': '6,3',
    'SC': '2,4',
    'SD': '3,4',
    'SE': '4,4',
    'TA': '5,4',
    'NW': '1,5',
    'NX': '2,5',
    'NY': '3,5',
    'NZ': '4,5',
    'OV': '5,5',
    'NR': '1,6',
    'NS': '2,6',
    'NT': '3,6',
    'NU': '4,6',
    'NL': '0,7',
    'NM': '1,7',
    'NN': '2,7',
    'NO': '3,7',
    'NF': '0,8',
    'NG': '1,8',
    'NH': '2,8',
    'NJ': '3,8',
    'NK': '4,8',
    'NA': '0,9',
    'NB': '1,9',
    'NC': '2,9',
    'ND': '3,9',
    'HW': '1,10',
    'HX': '2,10',
    'HY': '3,10',
    'HZ': '4,10',
    'HT': '3,11',
    'HU': '4,11',
    'HP': '4,12',
  };

  /// Converts a UK OS Grid Ref (e.g. 'NY 187 087') to [latitude, longitude]
  static List<double>? gridRefToLatLon(String gridRef) {
    final cleaned = gridRef.toUpperCase().replaceAll(RegExp(r'\s+'), '');
    final match = RegExp(r'^([A-Z]{2})(\d+)$').firstMatch(cleaned);
    if (match == null) return null;

    final letters = match.group(1)!;
    final digits = match.group(2)!;
    final rawOffset = _gridLetters[letters];
    if (rawOffset == null || digits.length % 2 != 0 || digits.length < 4) {
      return null;
    }

    final parts = rawOffset.split(',');
    final gridX = int.parse(parts[0]);
    final gridY = int.parse(parts[1]);

    final half = digits.length ~/ 2;
    final eStr = digits.substring(0, half).padRight(5, '0');
    final nStr = digits.substring(half).padRight(5, '0');

    final easting = gridX * 100000 + int.parse(eStr);
    final northing = gridY * 100000 + int.parse(nStr);

    return _osgb36ToWgs84(easting.toDouble(), northing.toDouble());
  }

  static List<double> _osgb36ToWgs84(double e, double n) {
    // Airy 1830 ellipsoid
    const a = 6377563.396;
    const b = 6356256.909;
    const f0 = 0.9996012717;
    const lat0 = 49.0 * math.pi / 180.0;
    const lon0 = -2.0 * math.pi / 180.0;
    const n0 = -100000.0;
    const e0 = 400000.0;
    const e2 = 1.0 - (b * b) / (a * a);
    const nVal = (a - b) / (a + b);
    const n2 = nVal * nVal;
    const n3 = nVal * nVal * nVal;

    var lat = lat0;
    var m = 0.0;
    do {
      lat = (n - n0 - m) / (a * f0) + lat;
      final ma = (1 + nVal + (5 / 4) * n2 + (5 / 4) * n3) * (lat - lat0);
      final mb =
          (3 * nVal + 3 * nVal * nVal + (21 / 8) * n3) *
          math.sin(lat - lat0) *
          math.cos(lat + lat0);
      final mc =
          ((15 / 8) * n2 + (15 / 8) * n3) *
          math.sin(2 * (lat - lat0)) *
          math.cos(2 * (lat + lat0));
      final md =
          (35 / 24) *
          n3 *
          math.sin(3 * (lat - lat0)) *
          math.cos(3 * (lat + lat0));
      m = b * f0 * (ma - mb + mc - md);
    } while ((n - n0 - m).abs() >= 0.00001);

    final cosLat = math.cos(lat);
    final sinLat = math.sin(lat);
    final nu = a * f0 / math.sqrt(1 - e2 * sinLat * sinLat);
    final rho = a * f0 * (1 - e2) / math.pow(1 - e2 * sinLat * sinLat, 1.5);
    final eta2 = nu / rho - 1;
    final tanLat = math.tan(lat);
    final tan2 = tanLat * tanLat;
    final tan4 = tan2 * tan2;
    final tan6 = tan4 * tan2;
    final secLat = 1.0 / cosLat;
    final nu3 = nu * nu * nu;
    final nu5 = nu3 * nu * nu;
    final nu7 = nu5 * nu * nu;

    final vii = tanLat / (2 * rho * nu);
    final viii =
        tanLat / (24 * rho * nu3) * (5 + 3 * tan2 + eta2 - 9 * tan2 * eta2);
    final ix = tanLat / (720 * rho * nu5) * (61 + 90 * tan2 + 45 * tan4);
    final x = secLat / nu;
    final xi = secLat / (6 * nu3) * (nu / rho + 2 * tan2);
    final xii = secLat / (120 * nu5) * (5 + 28 * tan2 + 24 * tan4);
    final xiia =
        secLat / (5040 * nu7) * (61 + 662 * tan2 + 1320 * tan4 + 720 * tan6);

    final dE = e - e0;
    final dE2 = dE * dE;
    final dE3 = dE2 * dE;
    final dE4 = dE2 * dE2;
    final dE5 = dE3 * dE2;
    final dE6 = dE3 * dE3;
    final dE7 = dE4 * dE3;

    final osgbLat = lat - vii * dE2 + viii * dE4 - ix * dE6;
    final osgbLon = lon0 + x * dE - xi * dE3 + xii * dE5 - xiia * dE7;

    // Helmert transformation OSGB36 -> WGS84
    final sinO = math.sin(osgbLat);
    final cosO = math.cos(osgbLat);
    final nuO = a / math.sqrt(1 - e2 * sinO * sinO);
    final x1 = nuO * cosO * math.cos(osgbLon);
    final y1 = nuO * cosO * math.sin(osgbLon);
    final z1 = (1 - e2) * nuO * sinO;

    const tx = 446.448;
    const ty = -125.157;
    const tz = 542.060;
    const s = -20.4894 * 1e-6;
    const rx = (0.1502 / 3600.0) * math.pi / 180.0;
    const ry = (0.2470 / 3600.0) * math.pi / 180.0;
    const rz = (0.8421 / 3600.0) * math.pi / 180.0;

    final x2 = tx + (1 + s) * x1 - rz * y1 + ry * z1;
    final y2 = ty + rz * x1 + (1 + s) * y1 - rx * z1;
    final z2 = tz - ry * x1 + rx * y1 + (1 + s) * z1;

    const aWgs = 6378137.0;
    const bWgs = 6356752.3142;
    const e2Wgs = 1.0 - (bWgs * bWgs) / (aWgs * aWgs);
    final p = math.sqrt(x2 * x2 + y2 * y2);
    var wgsLat = math.atan2(z2, p * (1 - e2Wgs));
    for (var i = 0; i < 6; i++) {
      final sinW = math.sin(wgsLat);
      final nuW = aWgs / math.sqrt(1 - e2Wgs * sinW * sinW);
      wgsLat = math.atan2(z2 + e2Wgs * nuW * sinW, p);
    }
    final wgsLon = math.atan2(y2, x2);

    final finalLat = double.parse(
      (wgsLat * 180.0 / math.pi).toStringAsFixed(6),
    );
    final finalLon = double.parse(
      (wgsLon * 180.0 / math.pi).toStringAsFixed(6),
    );
    return [finalLat, finalLon];
  }
}
