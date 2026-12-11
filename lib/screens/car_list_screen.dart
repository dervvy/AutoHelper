import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../models/car.dart';
import 'car_details_screen.dart';
import 'car_form_screen.dart';
import 'login_screen.dart';

class CarListScreen extends StatefulWidget {
  final ApiClient apiClient;

  const CarListScreen({super.key, required this.apiClient});

  @override
  State<CarListScreen> createState() => _CarListScreenState();
}

class _CarListScreenState extends State<CarListScreen> {
  final _searchController = TextEditingController();
  final List<Car> _cars = [];
  final Map<int, DateTime> _offlineSavedAt = {};

  bool _loading = true;
  bool _hasMore = false;
  bool _offlineList = false;
  String? _error;
  int _offset = 0;
  int _total = 0;
  static const int _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _loadCars(reset: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCars({required bool reset}) async {
    if (_loading && !reset) return;
    final requestGeneration = widget.apiClient.sessionGeneration;
    final requestUserId = widget.apiClient.currentUserId;

    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _offset = 0;
        _cars.clear();
        _offlineSavedAt.clear();
        _offlineList = false;
      }
    });

    try {
      final result = await widget.apiClient.getCars(
        search: _searchController.text,
        limit: _pageSize,
        offset: reset ? 0 : _offset,
      );
      if (requestGeneration != widget.apiClient.sessionGeneration ||
          requestUserId != widget.apiClient.currentUserId) {
        return;
      }
      final items = (result['items'] as List<dynamic>)
          .map((item) => Car.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
      if (!mounted) return;
      setState(() {
        _offlineList = false;
        _cars.addAll(items);
        _total = (result['total'] as num).toInt();
        _hasMore = result['has_more'] as bool? ?? false;
        _offset = _cars.length;
      });
    } on ApiException catch (error) {
      if (!mounted || error.staleSession) return;
      if (error.statusCode == 401) {
        _returnToLogin();
        return;
      }
      if (requestGeneration != widget.apiClient.sessionGeneration) return;

      if (error.statusCode == 0) {
        await _showCachedCardsOrError(
          error.message,
          requestGeneration: requestGeneration,
          requestUserId: requestUserId,
        );
      } else {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось обработать ответ сервера.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showCachedCardsOrError(
    String networkMessage, {
    required int requestGeneration,
    required int? requestUserId,
  }) async {
    try {
      final snapshots = await widget.apiClient.getCachedCards();
      if (!mounted ||
          requestGeneration != widget.apiClient.sessionGeneration ||
          requestUserId != widget.apiClient.currentUserId) {
        return;
      }
      if (snapshots.isEmpty) {
        setState(() {
          _offlineList = false;
          _error =
              '$networkMessage\nНет сохранённых карточек для офлайн-просмотра.';
        });
        return;
      }

      final cars = <Car>[];
      final timestamps = <int, DateTime>{};
      for (final snapshot in snapshots) {
        try {
          final car = Car.fromJson(snapshot.carJson);
          cars.add(car);
          timestamps[car.id] = snapshot.updatedAt;
        } catch (_) {
          // Ignore a damaged individual snapshot; other cards remain usable.
        }
      }

      if (cars.isEmpty) {
        setState(() {
          _offlineList = false;
          _error =
              '$networkMessage\nСохранённые карточки не удалось прочитать.';
        });
        return;
      }

      setState(() {
        _cars
          ..clear()
          ..addAll(cars);
        _offlineSavedAt
          ..clear()
          ..addAll(timestamps);
        _total = cars.length;
        _offset = cars.length;
        _hasMore = false;
        _offlineList = true;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _offlineList = false;
        _error = '$networkMessage\nНе удалось прочитать локальные карточки.';
      });
    }
  }

  void _returnToLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LoginScreen(apiClient: widget.apiClient),
      ),
      (_) => false,
    );
  }

  Future<void> _logout() async {
    setState(() => _loading = true);
    try {
      await widget.apiClient.logout();
    } catch (_) {
      // Always hide private screens and erase local session/cache on logout.
    } finally {
      if (mounted) _returnToLogin();
    }
  }

  Future<void> _addCar() async {
    if (_offlineList) return;
    final created = await Navigator.push<Car>(
      context,
      MaterialPageRoute(
        builder: (_) => CarFormScreen(apiClient: widget.apiClient),
      ),
    );
    if (created != null && mounted) {
      await _loadCars(reset: true);
    }
  }

  Future<void> _openCar(Car car) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CarDetailsScreen(apiClient: widget.apiClient, carId: car.id),
      ),
    );
    if (mounted) await _loadCars(reset: true);
  }

  String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day.$month.${local.year} в $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Мой гараж',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Выйти',
            onPressed: _loading ? null : _logout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadCars(reset: true),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_offlineList) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3D9),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.cloud_off, color: Color(0xFF8A5A00)),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Нет связи с сервером. Ниже показаны ранее открытые '
                        'карточки. Доступен только просмотр.',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Сохранённые карточки',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ] else ...[
              TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _loadCars(reset: true),
                decoration: InputDecoration(
                  hintText: 'Поиск по марке или модели',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'Очистить поиск',
                    onPressed: () {
                      _searchController.clear();
                      _loadCars(reset: true);
                    },
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Автомобилей: $_total',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (_error != null) ...[
              const SizedBox(height: 20),
              const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
              const SizedBox(height: 10),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _loading ? null : () => _loadCars(reset: true),
                icon: const Icon(Icons.refresh),
                label: const Text('Повторить запрос'),
              ),
            ] else if (_loading && _cars.isEmpty) ...[
              const SizedBox(height: 50),
              const Center(child: CircularProgressIndicator()),
            ] else if (_cars.isEmpty) ...[
              const SizedBox(height: 40),
              const Icon(
                Icons.directions_car_outlined,
                size: 58,
                color: Colors.grey,
              ),
              const SizedBox(height: 12),
              const Text('Автомобили не найдены', textAlign: TextAlign.center),
            ] else ...[
              for (final car in _cars)
                Card(
                  color: Colors.white,
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    onTap: () => _openCar(car),
                    contentPadding: const EdgeInsets.all(12),
                    leading: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5F0FC),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.directions_car,
                        color: Color(0xFF1769AA),
                        size: 29,
                      ),
                    ),
                    title: Text(
                      car.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      '${car.year} год · ${car.engineType}\n'
                      'Госномер: ${car.registrationNumber ?? 'Не указан'}\n'
                      'Пробег: ${formatMileage(car.mileage)} км'
                      '${_offlineList && _offlineSavedAt[car.id] != null ? '\nСнимок: ${_formatDateTime(_offlineSavedAt[car.id]!)}' : ''}',
                    ),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                  ),
                ),
              if (_hasMore && !_offlineList)
                OutlinedButton(
                  onPressed: _loading ? null : () => _loadCars(reset: false),
                  child: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Загрузить ещё'),
                ),
            ],
          ],
        ),
      ),
      floatingActionButton: _offlineList
          ? null
          : FloatingActionButton.extended(
              onPressed: _loading ? null : _addCar,
              icon: const Icon(Icons.add),
              label: const Text('Добавить авто'),
            ),
    );
  }
}
