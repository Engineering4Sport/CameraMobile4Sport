import 'dart:collection';

/// Czysty kontrakt kolejki zdarzeń offline (`cm4s_core`).
///
/// Przeznaczony do odpornego buforowania aktualizacji wyniku (np. YouTube Live
/// `liveChatMessages.insert` lub zdarzeń P2P) w warunkach niestabilnego Wi-Fi na hali.
abstract interface class OfflineEventQueue<T> {
  Future<void> enqueue(T event);
  Future<int> flush(Future<bool> Function(T event) dispatcher);
  int get pendingCount;
  Future<void> clear();
}

/// Ograniczona kolejka FIFO w pamięci z zachowaniem kolejności zdarzeń przy awarii sieci.
class InMemoryOfflineEventQueue<T> implements OfflineEventQueue<T> {
  final int maxCapacity;
  final Queue<T> _queue = Queue<T>();

  InMemoryOfflineEventQueue({this.maxCapacity = 256});

  @override
  int get pendingCount => _queue.length;

  @override
  Future<void> enqueue(T event) async {
    while (_queue.length >= maxCapacity) {
      _queue.removeFirst();
    }
    _queue.addLast(event);
  }

  @override
  Future<int> flush(Future<bool> Function(T event) dispatcher) async {
    var dispatched = 0;
    while (_queue.isNotEmpty) {
      final next = _queue.first;
      final ok = await dispatcher(next);
      if (!ok) break;
      _queue.removeFirst();
      dispatched++;
    }
    return dispatched;
  }

  @override
  Future<void> clear() async {
    _queue.clear();
  }
}
