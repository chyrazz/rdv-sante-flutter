/// Lecture tolérante du JSON renvoyé par l'API.
String asStr(dynamic v, [String d = '']) => v == null ? d : v.toString();

int asInt(dynamic v, [int d = 0]) =>
    v is num ? v.toInt() : (int.tryParse(asStr(v)) ?? d);

double? asDoubleOrNull(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse(asStr(v));

bool asBool(dynamic v) => v == true;

Map<String, dynamic> asMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<T> asList<T>(dynamic v, T Function(Map<String, dynamic>) f) => v is List
    ? v.whereType<Map>().map((e) => f(Map<String, dynamic>.from(e))).toList()
    : <T>[];

List<String> asStrList(dynamic v) =>
    v is List ? v.map((e) => e.toString()).toList() : <String>[];
