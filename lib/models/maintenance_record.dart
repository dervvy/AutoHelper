double _numberAsDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.parse(value);
  throw const FormatException('Ожидалось числовое значение в ответе API');
}

class MaintenancePart {
  final int id;
  final String name;
  final String? partNumber;
  final double quantity;
  final double unitPrice;

  const MaintenancePart({
    required this.id,
    required this.name,
    required this.partNumber,
    required this.quantity,
    required this.unitPrice,
  });

  factory MaintenancePart.fromJson(Map<String, dynamic> json) {
    return MaintenancePart(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      partNumber: json['part_number'] as String?,
      quantity: _numberAsDouble(json['quantity']),
      unitPrice: _numberAsDouble(json['unit_price']),
    );
  }
}

class MaintenanceRecord {
  final int id;
  final int carId;
  final String serviceDate;
  final int mileage;
  final String recordType;
  final String description;
  final double cost;
  final List<MaintenancePart> parts;

  const MaintenanceRecord({
    required this.id,
    required this.carId,
    required this.serviceDate,
    required this.mileage,
    required this.recordType,
    required this.description,
    required this.cost,
    required this.parts,
  });

  factory MaintenanceRecord.fromJson(Map<String, dynamic> json) {
    final rawParts = json['parts'] as List<dynamic>? ?? const [];
    return MaintenanceRecord(
      id: (json['id'] as num).toInt(),
      carId: (json['car_id'] as num).toInt(),
      serviceDate: json['service_date'] as String,
      mileage: (json['mileage'] as num).toInt(),
      recordType: json['record_type'] as String,
      description: json['description'] as String,
      cost: _numberAsDouble(json['cost']),
      parts: rawParts
          .map((item) => MaintenancePart.fromJson(
                Map<String, dynamic>.from(item as Map),
              ))
          .toList(),
    );
  }
}

String formatMoney(double value) =>
    value.toStringAsFixed(2).replaceAll('.', ',');
