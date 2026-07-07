double? optDouble(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

int? optInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
