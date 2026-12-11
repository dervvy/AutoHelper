import 'package:flutter_test/flutter_test.dart';
import 'package:car/models/car.dart';

void main() {
  test(
    'Автомобиль корректно разбирается из ответа API вместе с госномером',
    () {
      final car = Car.fromJson({
        'id': 12,
        'owner_id': 3,
        'brand': 'BMW',
        'model': '320i',
        'year': 2015,
        'mileage': 170000,
        'engine_type': 'Бензиновый',
        'fuel_type': 'АИ-95',
        'registration_number': 'А123ВС 161',
      });

      expect(car.id, 12);
      expect(car.ownerId, 3);
      expect(car.name, 'BMW 320i');
      expect(car.mileage, 170000);
      expect(car.registrationNumber, 'А123ВС 161');
    },
  );

  test('Старый ответ API без госномера остаётся совместимым', () {
    final car = Car.fromJson({
      'id': 13,
      'owner_id': 3,
      'brand': 'Toyota',
      'model': 'Camry',
      'year': 2020,
      'mileage': 85000,
      'engine_type': 'Бензиновый',
      'fuel_type': 'АИ-95',
    });

    expect(car.registrationNumber, isNull);
  });

  test('Пробег отображается с разделителями разрядов', () {
    expect(formatMileage(170000), '170 000');
    expect(formatMileage(0), '0');
  });
}
