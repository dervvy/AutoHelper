import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../models/car.dart';
import '../models/maintenance_record.dart';

class MaintenanceFormScreen extends StatefulWidget {
  final ApiClient apiClient;
  final Car car;
  final MaintenanceRecord? record;

  const MaintenanceFormScreen({
    super.key,
    required this.apiClient,
    required this.car,
    this.record,
  });

  @override
  State<MaintenanceFormScreen> createState() => _MaintenanceFormScreenState();
}

class _MaintenanceFormScreenState extends State<MaintenanceFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _mileageController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _costController;
  final List<_PartDraft> _parts = [];
  late DateTime _serviceDate;
  String _recordType = 'ТО';
  bool _saving = false;
  String? _error;

  // Один ключ используется при повторной отправке этой же формы.
  // Это защищает от дублирования записи, если ответ сервера потерялся.
  late final String _idempotencyKey;

  static const _recordTypes = ['ТО', 'Ремонт', 'Диагностика', 'Другое'];

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    _serviceDate = record == null
        ? DateTime.now()
        : (DateTime.tryParse(record.serviceDate) ?? DateTime.now());
    _recordType = record?.recordType ?? 'ТО';
    _idempotencyKey = DateTime.now().microsecondsSinceEpoch.toString();
    _mileageController = TextEditingController(
      text: (record?.mileage ?? widget.car.mileage).toString(),
    );
    _descriptionController = TextEditingController(
      text: record?.description ?? '',
    );
    _costController = TextEditingController(
      text: record?.cost.toString() ?? '0',
    );
    if (record != null) {
      _parts.addAll(record.parts.map((part) => _PartDraft(
            name: part.name,
            partNumber: part.partNumber ?? '',
            quantity: part.quantity.toString(),
            unitPrice: part.unitPrice.toString(),
          )));
    }
  }

  @override
  void dispose() {
    _mileageController.dispose();
    _descriptionController.dispose();
    _costController.dispose();
    for (final part in _parts) {
      part.dispose();
    }
    super.dispose();
  }

  String _dateForApi(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '${value.year}-$month-$day';
  }

  String _dateForDisplay(DateTime value) {
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');
    return '$day.$month.${value.year}';
  }

  Future<void> _selectDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _serviceDate,
      firstDate: DateTime(1990),
      lastDate: DateTime.now(),
      helpText: 'Дата обслуживания',
    );
    if (selected != null && mounted) {
      setState(() => _serviceDate = selected);
    }
  }

  void _addPart() {
    setState(() => _parts.add(_PartDraft()));
  }

  void _removePart(int index) {
    setState(() {
      _parts.removeAt(index).dispose();
    });
  }

  String? _validateMileage(String? value) {
    final mileage = int.tryParse(value?.trim() ?? '');
    if (mileage == null) return 'Введите пробег целым числом';
    if (mileage < 0) return 'Пробег не может быть отрицательным';
    if (widget.record == null && mileage < widget.car.mileage) {
      return 'Пробег не может быть меньше текущего: ${widget.car.mileage} км';
    }
    return null;
  }

  String? _validateDescription(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Опишите выполненные работы';
    }
    if (value.trim().length > 2000) {
      return 'Не более 2000 символов';
    }
    return null;
  }

  String? _validateCost(String? value) {
    final cost = double.tryParse((value ?? '').trim().replaceAll(',', '.'));
    if (cost == null || cost < 0) {
      return 'Введите неотрицательную сумму';
    }
    return null;
  }

  String? _validatePartName(_PartDraft part, String? value) {
    final name = value?.trim() ?? '';
    final hasOtherValues = part.partNumberController.text.trim().isNotEmpty ||
        part.quantityController.text.trim().isNotEmpty ||
        part.unitPriceController.text.trim().isNotEmpty;
    if (name.isEmpty && hasOtherValues) {
      return 'Укажите название детали';
    }
    return null;
  }

  String? _validatePartQuantity(_PartDraft part, String? value) {
    if (part.nameController.text.trim().isEmpty &&
        (value == null || value.trim().isEmpty)) {
      return null;
    }
    final quantity = double.tryParse((value ?? '').trim().replaceAll(',', '.'));
    if (quantity == null || quantity <= 0) {
      return 'Количество должно быть больше нуля';
    }
    return null;
  }

  String? _validatePartPrice(_PartDraft part, String? value) {
    if (part.nameController.text.trim().isEmpty &&
        (value == null || value.trim().isEmpty)) {
      return null;
    }
    final price = double.tryParse((value ?? '').trim().replaceAll(',', '.'));
    if (price == null || price < 0) {
      return 'Цена не может быть отрицательной';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    final parts = <Map<String, dynamic>>[];
    for (final part in _parts) {
      final name = part.nameController.text.trim();
      if (name.isEmpty) continue;
      parts.add({
        'name': name,
        'part_number': part.partNumberController.text.trim().isEmpty
            ? null
            : part.partNumberController.text.trim(),
        'quantity': double.parse(
          part.quantityController.text.trim().replaceAll(',', '.'),
        ),
        'unit_price': double.parse(
          part.unitPriceController.text.trim().replaceAll(',', '.'),
        ),
      });
    }

    final payload = <String, dynamic>{
      'service_date': _dateForApi(_serviceDate),
      'mileage': int.parse(_mileageController.text.trim()),
      'record_type': _recordType,
      'description': _descriptionController.text.trim(),
      'cost': double.parse(_costController.text.trim().replaceAll(',', '.')),
      'parts': parts,
    };

    try {
      final existingRecord = widget.record;
      if (existingRecord == null) {
        payload['idempotency_key'] = _idempotencyKey;
        await widget.apiClient.createMaintenanceRecord(widget.car.id, payload);
      } else {
        await widget.apiClient.updateMaintenanceRecord(
          widget.car.id,
          existingRecord.id,
          payload,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось сохранить запись обслуживания.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildPartCard(_PartDraft part, int index) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Запчасть ${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Удалить запчасть',
                  onPressed: _saving ? null : () => _removePart(index),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),
            TextFormField(
              controller: part.nameController,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'Название запчасти'),
              validator: (value) => _validatePartName(part, value),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: part.partNumberController,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'Артикул (необязательно)'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: part.quantityController,
                    enabled: !_saving,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Количество'),
                    validator: (value) => _validatePartQuantity(part, value),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: part.unitPriceController,
                    enabled: !_saving,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Цена за единицу'),
                    validator: (value) => _validatePartPrice(part, value),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final car = widget.car;
    final isEditing = widget.record != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? 'Редактирование обслуживания' : 'Новая запись обслуживания',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              car.name,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text('Текущий пробег: ${formatMileage(car.mileage)} км'),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _saving ? null : _selectDate,
              icon: const Icon(Icons.calendar_today),
              label: Text('Дата: ${_dateForDisplay(_serviceDate)}'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _recordType,
              decoration: const InputDecoration(
                labelText: 'Тип записи',
                prefixIcon: Icon(Icons.build),
              ),
              items: _recordTypes
                  .map((type) => DropdownMenuItem(value: type, child: Text(type)))
                  .toList(),
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _recordType = value);
                    },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _mileageController,
              enabled: !_saving,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Пробег на момент обслуживания, км',
                prefixIcon: Icon(Icons.speed),
              ),
              validator: _validateMileage,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _descriptionController,
              enabled: !_saving,
              minLines: 3,
              maxLines: 5,
              maxLength: 2000,
              decoration: const InputDecoration(
                labelText: 'Описание выполненных работ',
                alignLabelWithHint: true,
              ),
              validator: _validateDescription,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _costController,
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Общая стоимость, ₽',
                prefixIcon: Icon(Icons.payments_outlined),
              ),
              validator: _validateCost,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Запчасти',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton.icon(
                  onPressed: _saving ? null : _addPart,
                  icon: const Icon(Icons.add),
                  label: const Text('Добавить'),
                ),
              ],
            ),
            if (_parts.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Запчасти можно не указывать.'),
              )
            else
              for (var index = 0; index < _parts.length; index++)
                _buildPartCard(_parts[index], index),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: Colors.red),
              ),
            ],
            const SizedBox(height: 16),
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
                _saving
                    ? 'Сохранение...'
                    : (isEditing ? 'Сохранить изменения' : 'Сохранить запись'),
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

class _PartDraft {
  final TextEditingController nameController;
  final TextEditingController partNumberController;
  final TextEditingController quantityController;
  final TextEditingController unitPriceController;

  _PartDraft({
    String name = '',
    String partNumber = '',
    String quantity = '1',
    String unitPrice = '0',
  })  : nameController = TextEditingController(text: name),
        partNumberController = TextEditingController(text: partNumber),
        quantityController = TextEditingController(text: quantity),
        unitPriceController = TextEditingController(text: unitPrice);

  void dispose() {
    nameController.dispose();
    partNumberController.dispose();
    quantityController.dispose();
    unitPriceController.dispose();
  }
}
