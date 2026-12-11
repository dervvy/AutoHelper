import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:car/storage/car_snapshot_store.dart';

void main() {
  test(
    'Локальный снимок восстанавливает автомобиль и историю обслуживания',
    () {
      final snapshot = CachedCarSnapshot.fromRow({
        'user_id': 4,
        'car_id': 21,
        'car_json': jsonEncode({
          'id': 21,
          'owner_id': 4,
          'brand': 'Toyota',
          'model': 'Camry',
          'year': 2020,
          'mileage': 85000,
          'engine_type': 'Бензиновый',
          'fuel_type': 'АИ-95',
          'registration_number': 'А123ВС 161',
        }),
        'maintenance_json': jsonEncode([
          {
            'id': 7,
            'car_id': 21,
            'service_date': '2026-10-12',
            'mileage': 84000,
            'record_type': 'ТО',
            'description': 'Замена масла',
            'cost': 6500,
            'parts': [],
          },
        ]),
        'updated_at': '2026-12-10T18:00:00.000Z',
      });

      expect(snapshot.userId, 4);
      expect(snapshot.carId, 21);
      expect(snapshot.carJson['brand'], 'Toyota');
      expect(snapshot.carJson['registration_number'], 'А123ВС 161');
      expect(snapshot.maintenanceJson, hasLength(1));
      expect(snapshot.maintenanceJson.first['description'], 'Замена масла');
    },
  );
}
