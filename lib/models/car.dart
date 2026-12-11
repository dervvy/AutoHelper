class Car {
  final int id;
  final int ownerId;
  final String brand;
  final String model;
  final int year;
  final int mileage;
  final String engineType;
  final String fuelType;
  final String? registrationNumber;

  const Car({
    required this.id,
    required this.ownerId,
    required this.brand,
    required this.model,
    required this.year,
    required this.mileage,
    required this.engineType,
    required this.fuelType,
    this.registrationNumber,
  });

  String get name => '$brand $model';

  factory Car.fromJson(Map<String, dynamic> json) {
    return Car(
      id: (json['id'] as num).toInt(),
      ownerId: (json['owner_id'] as num).toInt(),
      brand: json['brand'] as String,
      model: json['model'] as String,
      year: (json['year'] as num).toInt(),
      mileage: (json['mileage'] as num).toInt(),
      engineType: json['engine_type'] as String,
      fuelType: json['fuel_type'] as String,
      registrationNumber:
          (json['registration_number'] as String?)?.trim().isNotEmpty == true
          ? (json['registration_number'] as String).trim()
          : null,
    );
  }

  Map<String, dynamic> toApiJson() => {
    'brand': brand,
    'model': model,
    'year': year,
    'mileage': mileage,
    'engine_type': engineType,
    'fuel_type': fuelType,
    'registration_number': registrationNumber,
  };
}

String formatMileage(int mileage) {
  return mileage.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => ' ',
  );
}
