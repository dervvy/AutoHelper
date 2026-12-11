import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../api/api_client.dart';
import '../models/car.dart';
import '../models/maintenance_record.dart';
import 'car_form_screen.dart';
import 'maintenance_form_screen.dart';
import 'login_screen.dart';

class CarDetailsScreen extends StatefulWidget {
  final ApiClient apiClient;
  final int carId;

  const CarDetailsScreen({
    super.key,
    required this.apiClient,
    required this.carId,
  });

  @override
  State<CarDetailsScreen> createState() => _CarDetailsScreenState();
}

class _CarDetailsScreenState extends State<CarDetailsScreen> {
  Car? _car;
  List<MaintenanceRecord> _records = [];
  bool _loading = true;
  bool _deleting = false;
  bool _addingMaintenance = false;
  bool _maintenanceActionInProgress = false;
  bool _offlineSnapshot = false;
  DateTime? _lastSuccessfulUpdate;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final requestGeneration = widget.apiClient.sessionGeneration;
    final requestUserId = widget.apiClient.currentUserId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final carJson = await widget.apiClient.getCar(widget.carId);
      if (requestGeneration != widget.apiClient.sessionGeneration ||
          requestUserId != widget.apiClient.currentUserId) {
        return;
      }
      final maintenanceJson = await widget.apiClient.getMaintenanceRecords(
        widget.carId,
      );
      if (requestGeneration != widget.apiClient.sessionGeneration ||
          requestUserId != widget.apiClient.currentUserId) {
        return;
      }
      final car = Car.fromJson(carJson);
      final records = maintenanceJson.map(MaintenanceRecord.fromJson).toList();
      final updatedAt = DateTime.now();

      // Cache writes are best-effort: a temporary local database problem
      // must not hide a successful response from the server.
      try {
        await widget.apiClient.saveCarSnapshot(
          carId: widget.carId,
          carJson: carJson,
          maintenanceJson: maintenanceJson,
        );
      } catch (_) {
        // The live server response is still displayed.
      }

      if (!mounted ||
          requestGeneration != widget.apiClient.sessionGeneration ||
          requestUserId != widget.apiClient.currentUserId) {
        return;
      }
      setState(() {
        _car = car;
        _records = records;
        _offlineSnapshot = false;
        _lastSuccessfulUpdate = updatedAt;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted || error.staleSession) return;
      if (error.statusCode == 401) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => LoginScreen(apiClient: widget.apiClient),
          ),
          (_) => false,
        );
        return;
      }
      if (requestGeneration != widget.apiClient.sessionGeneration) return;

      if (error.statusCode == 0) {
        try {
          final snapshot = await widget.apiClient.getCarSnapshot(widget.carId);
          if (requestGeneration != widget.apiClient.sessionGeneration ||
              requestUserId != widget.apiClient.currentUserId) {
            return;
          }
          if (snapshot != null && mounted) {
            setState(() {
              _car = Car.fromJson(snapshot.carJson);
              _records = snapshot.maintenanceJson
                  .map(MaintenanceRecord.fromJson)
                  .toList();
              _offlineSnapshot = true;
              _lastSuccessfulUpdate = snapshot.updatedAt;
              _error = null;
            });
            return;
          }
        } catch (_) {
          // Fall through to the explicit no-snapshot error below.
        }
      }
      if (!mounted) return;

      setState(() {
        _car = null;
        _records = [];
        _offlineSnapshot = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _car = null;
        _records = [];
        _offlineSnapshot = false;
        _error = 'Не удалось загрузить карточку автомобиля.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    if (_offlineSnapshot) return;
    final car = _car;
    if (car == null) return;
    final result = await Navigator.push<Car>(
      context,
      MaterialPageRoute(
        builder: (_) => CarFormScreen(apiClient: widget.apiClient, car: car),
      ),
    );
    if (result != null && mounted) await _load();
  }

  Future<void> _addMaintenance() async {
    if (_offlineSnapshot) return;
    final car = _car;
    if (car == null || _addingMaintenance) return;
    setState(() => _addingMaintenance = true);
    try {
      final created = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              MaintenanceFormScreen(apiClient: widget.apiClient, car: car),
        ),
      );
      if (created == true && mounted) await _load();
    } finally {
      if (mounted) setState(() => _addingMaintenance = false);
    }
  }

  Future<void> _editMaintenance(MaintenanceRecord record) async {
    if (_offlineSnapshot) return;
    final car = _car;
    if (car == null || _maintenanceActionInProgress) return;

    setState(() => _maintenanceActionInProgress = true);
    try {
      final updated = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => MaintenanceFormScreen(
            apiClient: widget.apiClient,
            car: car,
            record: record,
          ),
        ),
      );
      if (updated == true && mounted) await _load();
    } finally {
      if (mounted) setState(() => _maintenanceActionInProgress = false);
    }
  }

  Future<void> _deleteMaintenance(MaintenanceRecord record) async {
    if (_offlineSnapshot || _maintenanceActionInProgress) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить запись обслуживания?'),
        content: Text(
          'Запись «${record.recordType}» от ${_displayDate(record.serviceDate)} будет удалена вместе с её запчастями.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _maintenanceActionInProgress = true;
      _error = null;
    });
    try {
      await widget.apiClient.deleteMaintenanceRecord(widget.carId, record.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Запись обслуживания удалена')),
      );
      await _load();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Не удалось удалить запись обслуживания.');
      }
    } finally {
      if (mounted) setState(() => _maintenanceActionInProgress = false);
    }
  }

  Future<void> _delete() async {
    if (_offlineSnapshot) return;
    final car = _car;
    if (car == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить автомобиль?'),
        content: Text(
          'Удалить ${car.name}? История обслуживания также будет удалена.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.apiClient.deleteCar(car.id);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось удалить автомобиль.');
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day.$month.${local.year} в $hour:$minute';
  }

  String _displayDate(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return value;
    final day = parsed.day.toString().padLeft(2, '0');
    final month = parsed.month.toString().padLeft(2, '0');
    return '$day.$month.${parsed.year}';
  }

  /// Shares only public vehicle information. Account IDs, maintenance history,
  /// parts, costs and session tokens are deliberately excluded.
  Future<void> _shareCar() async {
    final car = _car;
    if (car == null) return;

    final shareText = [
      'Автомобиль: ${car.name}',
      'Год выпуска: ${car.year}',
      'Пробег: ${formatMileage(car.mileage)} км',
      'Двигатель: ${car.engineType}',
      'Топливо: ${car.fuelType}',
      '',
      'Информация из приложения «АвтоПомощник».',
    ].join('\n');

    try {
      await SharePlus.instance.share(
        ShareParams(title: 'Автомобиль ${car.name}', text: shareText),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть меню «Поделиться».')),
      );
    }
  }

  Widget _buildMaintenanceCard(MaintenanceRecord record) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    record.recordType,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${formatMoney(record.cost)} ₽',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1769AA),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Действия с записью',
                  enabled: !_maintenanceActionInProgress && !_offlineSnapshot,
                  onSelected: (action) {
                    if (action == 'edit') {
                      _editMaintenance(record);
                    } else if (action == 'delete') {
                      _deleteMaintenance(record);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Редактировать')),
                    PopupMenuItem(value: 'delete', child: Text('Удалить')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _MetaItem(
                  icon: Icons.calendar_today,
                  text: _displayDate(record.serviceDate),
                ),
                _MetaItem(
                  icon: Icons.speed,
                  text: '${formatMileage(record.mileage)} км',
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(record.description),
            if (record.parts.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Запчасти',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              for (final part in record.parts)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '• ${part.name}'
                    '${part.partNumber == null ? '' : ' (${part.partNumber})'}'
                    ' — ${part.quantity} × ${formatMoney(part.unitPrice)} ₽',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final car = _car;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Карточка автомобиля'),
        actions: [
          IconButton(
            tooltip: 'Поделиться автомобилем',
            onPressed: car == null ? null : _shareCar,
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(
            tooltip: 'Обновить',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading && car == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && car == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            )
          : car == null
          ? const Center(child: Text('Автомобиль не найден'))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_offlineSnapshot) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3D9),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.cloud_off, color: Color(0xFF8A5A00)),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Офлайн-снимок. Доступен только просмотр.',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          if (_lastSuccessfulUpdate != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Последнее успешное обновление: ${_formatDateTime(_lastSuccessfulUpdate!)}',
                            ),
                          ],
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: _loading ? null : _load,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Повторить подключение'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.directions_car,
                          size: 72,
                          color: Color(0xFF1769AA),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          car.name,
                          style: const TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text('${car.year} год выпуска'),
                        const SizedBox(height: 18),
                        Text(
                          '${formatMileage(car.mileage)} км',
                          style: const TextStyle(
                            color: Color(0xFF1769AA),
                            fontSize: 27,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Text('Текущий пробег'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _InfoTile(title: 'Марка', value: car.brand),
                  _InfoTile(title: 'Модель', value: car.model),
                  _InfoTile(
                    title: 'Государственный номер',
                    value: car.registrationNumber ?? 'Не указан',
                  ),
                  _InfoTile(title: 'Год выпуска', value: '${car.year}'),
                  _InfoTile(title: 'Двигатель', value: car.engineType),
                  _InfoTile(title: 'Топливо', value: car.fuelType),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'История обслуживания',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text('${_records.length} записей'),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_records.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Text(
                        'История обслуживания пока пустая. '
                        'Добавьте первое ТО или ремонт.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    for (final record in _records)
                      _buildMaintenanceCard(record),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed:
                        _offlineSnapshot || _addingMaintenance || _loading
                        ? null
                        : _addMaintenance,
                    icon: _addingMaintenance
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add),
                    label: const Text('Добавить ТО или ремонт'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                  const SizedBox(height: 22),
                  OutlinedButton.icon(
                    onPressed: _offlineSnapshot || _deleting ? null : _edit,
                    icon: const Icon(Icons.edit),
                    label: const Text('Редактировать автомобиль'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _offlineSnapshot || _deleting ? null : _delete,
                    icon: _deleting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_outline),
                    label: const Text('Удалить автомобиль'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      minimumSize: const Size.fromHeight(50),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final String title;
  final String value;

  const _InfoTile({required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(title),
        trailing: Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  final IconData icon;
  final String text;

  const _MetaItem({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: Colors.grey[700]),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(color: Colors.grey[700], fontSize: 12)),
      ],
    );
  }
}
