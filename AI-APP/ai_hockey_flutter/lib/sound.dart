import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

enum WaveType { square, triangle, sawtooth }

class _Tone {
  final double freq;
  final double duration;
  final WaveType type;
  final double vol;
  final double delay;
  const _Tone(this.freq, this.duration, this.type, this.vol, this.delay);
}

/// Synthesizes short beep effects on the fly (mirrors the original
/// WebAudio oscillator-based sfx) and plays them via [audioplayers].
class SoundFx {
  SoundFx() {
    _wall = _buildWav(const [_Tone(320, 0.05, WaveType.square, 0.15, 0)]);
    _hit = _buildWav(const [_Tone(200, 0.07, WaveType.triangle, 0.28, 0)]);
    _goal = _buildWav(const [
      _Tone(660, 0.12, WaveType.square, 0.3, 0),
      _Tone(880, 0.16, WaveType.square, 0.28, 0.1),
    ]);
    _lose = _buildWav(const [
      _Tone(220, 0.2, WaveType.sawtooth, 0.3, 0),
      _Tone(160, 0.25, WaveType.sawtooth, 0.3, 0.18),
      _Tone(110, 0.35, WaveType.sawtooth, 0.3, 0.36),
    ]);
    _win = _buildWav(const [
      _Tone(523, 0.14, WaveType.triangle, 0.3, 0),
      _Tone(659, 0.14, WaveType.triangle, 0.3, 0.12),
      _Tone(784, 0.22, WaveType.triangle, 0.3, 0.24),
    ]);
  }

  bool enabled = true;

  late final Uint8List _wall;
  late final Uint8List _hit;
  late final Uint8List _goal;
  late final Uint8List _lose;
  late final Uint8List _win;

  final List<AudioPlayer> _pool = [];
  int _poolIndex = 0;
  static const int _poolSize = 6;

  void _ensurePool() {
    if (_pool.isNotEmpty) return;
    for (var i = 0; i < _poolSize; i++) {
      _pool.add(AudioPlayer()..audioCache.prefix = '');
    }
  }

  Future<void> _play(Uint8List bytes) async {
    if (!enabled) return;
    _ensurePool();
    final player = _pool[_poolIndex];
    _poolIndex = (_poolIndex + 1) % _poolSize;
    await player.play(BytesSource(bytes, mimeType: 'audio/wav'));
  }

  void wall() => _play(_wall);
  void hit() => _play(_hit);
  void goal() => _play(_goal);
  void lose() => _play(_lose);
  void win() => _play(_win);

  static const int _sampleRate = 44100;

  Uint8List _buildWav(List<_Tone> tones) {
    double totalDuration = 0;
    for (final t in tones) {
      totalDuration = math.max(totalDuration, t.delay + t.duration);
    }
    final totalSamples = (totalDuration * _sampleRate).ceil() + 1;
    final samples = Float32List(totalSamples);

    for (final t in tones) {
      final startSample = (t.delay * _sampleRate).round();
      final toneSamples = (t.duration * _sampleRate).round();
      for (var i = 0; i < toneSamples; i++) {
        final idx = startSample + i;
        if (idx >= totalSamples) break;
        final time = i / _sampleRate;
        final phase = (t.freq * time) % 1.0;
        double wave;
        switch (t.type) {
          case WaveType.square:
            wave = phase < 0.5 ? 1.0 : -1.0;
            break;
          case WaveType.triangle:
            wave = 2 * (2 * (phase - (phase + 0.5).floor())).abs() - 1;
            break;
          case WaveType.sawtooth:
            wave = 2 * (phase - 0.5);
            break;
        }
        // Exponential decay envelope from vol down to ~0.001, matching
        // gain.gain.exponentialRampToValueAtTime(0.001, t0 + duration).
        final progress = i / toneSamples;
        final envelope = t.vol * math.pow(0.001 / t.vol, progress).toDouble();
        samples[idx] += wave * envelope;
      }
    }

    final pcm = Int16List(totalSamples);
    for (var i = 0; i < totalSamples; i++) {
      final clamped = samples[i].clamp(-1.0, 1.0);
      pcm[i] = (clamped * 32767).round();
    }
    return _pcmToWav(pcm, _sampleRate);
  }

  Uint8List _pcmToWav(Int16List pcm, int sampleRate) {
    final dataLength = pcm.lengthInBytes;
    final buffer = ByteData(44 + dataLength);
    var offset = 0;

    void writeString(String s) {
      for (final c in s.codeUnits) {
        buffer.setUint8(offset, c);
        offset += 1;
      }
    }

    void writeUint32(int v) {
      buffer.setUint32(offset, v, Endian.little);
      offset += 4;
    }

    void writeUint16(int v) {
      buffer.setUint16(offset, v, Endian.little);
      offset += 2;
    }

    writeString('RIFF');
    writeUint32(36 + dataLength);
    writeString('WAVE');
    writeString('fmt ');
    writeUint32(16);
    writeUint16(1); // PCM
    writeUint16(1); // mono
    writeUint32(sampleRate);
    writeUint32(sampleRate * 2); // byte rate
    writeUint16(2); // block align
    writeUint16(16); // bits per sample
    writeString('data');
    writeUint32(dataLength);

    final bytes = buffer.buffer.asUint8List();
    final pcmBytes = pcm.buffer.asUint8List();
    bytes.setRange(44, 44 + dataLength, pcmBytes);
    return bytes;
  }

  void dispose() {
    for (final p in _pool) {
      p.dispose();
    }
    _pool.clear();
  }
}
