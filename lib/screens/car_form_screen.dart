import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../models/car.dart';

class CarFormScreen extends StatefulWidget {
  final ApiClient apiClient;
  final Car? car;

  const CarFormScreen({super.key, required this.apiClient, this.car});

  @override
  State<CarFormScreen> createState() => _CarFormScreenState();
}

class _CarFormScreenState extends State<CarFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _brandController;
  late final TextEditingController _modelController;
  late final TextEditingController _yearController;
  late final TextEditingController _mileageController;
  late final TextEditingController _registrationNumberController;
  String _engineType = 'Бензиновый';
  String _fuelType = 'АИ-95';
  bool _saving = false;
  String? _error;

  static const _engineTypes = [
    'Бензиновый',
    'Дизельный',
    'Гибридный',
    'Электрический',
    'Газовый',
  ];
  static const _fuelTypes = [
    'АИ-92',
    'АИ-95',
    'АИ-98',
    'Дизель',
    'Газ',
    'Электричество',
    'Гибрид',
  ];

  @override
  void initState() {
    super.initState();
    final car = widget.car;
    _brandController = TextEditingController(text: car?.brand ?? '');
    _modelController = TextEditingController(text: car?.model ?? '');
    _yearController = TextEditingController(
      text: car?.year.toString() ?? DateTime.now().year.toString(),
    );
    _mileageController = TextEditingController(
      text: car?.mileage.toString() ?? '0',
    );
    _registrationNumberController = TextEditingController(
      text: car?.registrationNumber ?? '',
    );
    if (car != null) {
      _engineType = car.engineType;
      _fuelType = car.fuelType;
    }
  }

  @override
  void dispose() {
    _brandController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _mileageController.dispose();
    _registrationNumberController.dispose();
    super.dispose();
  }

  String? _required(String? value, String field) {
    if (value == null || value.trim().isEmpty) return 'Введите $field';
    return null;
  }

  String? _validateYear(String? value) {
    final year = int.tryParse(value?.trim() ?? '');
    if (year == null) return 'Введите год числом';
    if (year < 1900 || year > DateTime.now().year + 1) {
      return 'Укажите год от 1900 до ${DateTime.now().year + 1}';
    }
    return null;
  }

  String? _validateMileage(String? value) {
    final mileage = int.tryParse(value?.trim() ?? '');
    if (mileage == null || mileage < 0) {
      return 'Пробег должен быть неотрицательным целым числом';
    }
    if (widget.car != null && mileage < widget.car!.mileage) {
      return 'Пробег нельзя уменьшить. Сейчас: ${widget.car!.mileage} км';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final data = <String, dynamic>{
      'brand': _brandController.text.trim(),
      'model': _modelController.text.trim(),
      'year': int.parse(_yearController.text.trim()),
      'mileage': int.parse(_mileageController.text.trim()),
      'engine_type': _engineType,
      'fuel_type': _fuelType,
      'registration_number': _registrationNumberController.text.trim().isEmpty
          ? null
          : _registrationNumberController.text.trim().toUpperCase(),
    };

    try {
      final json = widget.car == null
          ? await widget.apiClient.createCar(data)
          : await widget.apiClient.updateCar(widget.car!.id, data);
      final savedCar = Car.fromJson(json);
      if (!mounted) return;
      Navigator.pop(context, savedCar);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось сохранить автомобиль.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.car != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Редактирование' : 'Новый автомобиль'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _brandController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Марка',
                prefixIcon: Icon(Icons.directions_car),
              ),
              validator: (value) => _required(value, 'марку'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _modelController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Модель',
                prefixIcon: Icon(Icons.car_rental),
              ),
              validator: (value) => _required(value, 'модель'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _yearController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Год выпуска',
                prefixIcon: Icon(Icons.calendar_today),
              ),
              validator: _validateYear,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _mileageController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Пробег, км',
                prefixIcon: Icon(Icons.speed),
              ),
              validator: _validateMileage,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _registrationNumberController,
              textCapitalization: TextCapitalization.characters,
              maxLength: 32,
              decoration: const InputDecoration(
                labelText: 'Государственный номер',
                hintText: 'Например, А123ВС 161',
                helperText: 'Необязательное поле. Можно оставить пустым.',
                prefixIcon: Icon(Icons.confirmation_number_outlined),
              ),
              validator: (value) {
                if ((value ?? '').trim().length > 32) {
                  return 'Номер не должен превышать 32 символа';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _engineType,
              decoration: const InputDecoration(
                labelText: 'Тип двигателя',
                prefixIcon: Icon(Icons.engineering),
              ),
              items: _engineTypes
                  .map(
                    (item) => DropdownMenuItem(value: item, child: Text(item)),
                  )
                  .toList(),
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _engineType = value);
                    },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _fuelType,
              decoration: const InputDecoration(
                labelText: 'Тип топлива',
                prefixIcon: Icon(Icons.local_gas_station),
              ),
              items: _fuelTypes
                  .map(
                    (item) => DropdownMenuItem(value: item, child: Text(item)),
                  )
                  .toList(),
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _fuelType = value);
                    },
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save),
              label: Text(
                editing ? 'Сохранить изменения' : 'Добавить автомобиль',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
