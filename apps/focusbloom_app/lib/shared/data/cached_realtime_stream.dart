import 'dart:async';

class CachedRealtimeStream<T> {
  CachedRealtimeStream(this._createSource);

  final Stream<T> Function() _createSource;

  final StreamController<T> _events = StreamController<T>.broadcast(sync: true);

  StreamSubscription<T>? _sourceSubscription;
  T? _latestValue;
  Object? _latestError;
  StackTrace? _latestStackTrace;
  bool _hasLatestValue = false;
  bool _hasLatestError = false;
  int _listenerCount = 0;

  Stream<T> get stream {
    return Stream<T>.multi((listener) {
      _listenerCount += 1;
      _ensureSourceSubscription();

      if (_hasLatestValue) {
        listener.add(_latestValue as T);
      } else if (_hasLatestError) {
        listener.addError(_latestError!, _latestStackTrace);
      }

      final eventSubscription = _events.stream.listen(
        listener.add,
        onError: listener.addError,
        onDone: listener.close,
      );

      listener.onCancel = () async {
        await eventSubscription.cancel();
        _listenerCount -= 1;
        if (_listenerCount <= 0) {
          _listenerCount = 0;
          await _stopSourceSubscription();
        }
      };
    });
  }

  void _ensureSourceSubscription() {
    if (_sourceSubscription != null) return;
    _sourceSubscription = _createSource().listen(
      (value) {
        _latestValue = value;
        _hasLatestValue = true;
        _latestError = null;
        _latestStackTrace = null;
        _hasLatestError = false;
        _events.add(value);
      },
      onError: (Object error, StackTrace stackTrace) {
        _latestError = error;
        _latestStackTrace = stackTrace;
        _hasLatestError = true;
        _events.addError(error, stackTrace);
      },
    );
  }

  Future<void> _stopSourceSubscription() async {
    await _sourceSubscription?.cancel();
    _sourceSubscription = null;
  }

  Future<void> dispose() async {
    await _stopSourceSubscription();
    await _events.close();
  }
}
