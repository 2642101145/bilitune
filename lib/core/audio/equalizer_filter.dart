enum EqualizerPreset {
  flat,
  bass,
  treble,
  pop,
  rock,
  classical,
  vocal,
  custom,
}

extension EqualizerPresetLabel on EqualizerPreset {
  String get label => switch (this) {
    EqualizerPreset.flat => '原声',
    EqualizerPreset.bass => '低音增强',
    EqualizerPreset.treble => '高音增强',
    EqualizerPreset.pop => '流行',
    EqualizerPreset.rock => '摇滚',
    EqualizerPreset.classical => '古典',
    EqualizerPreset.vocal => '人声',
    EqualizerPreset.custom => '自定义',
  };
}

const equalizerFrequencies = <int>[
  31,
  62,
  125,
  250,
  500,
  1000,
  2000,
  4000,
  8000,
  16000,
];

const equalizerGainMin = -12.0;
const equalizerGainMax = 12.0;

const _flatGains = <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
const _bassGains = <double>[7, 6, 4, 2, 0, -1, -1, -1, -1, -1];
const _trebleGains = <double>[-1, -1, -1, 0, 1, 3, 4, 5, 5, 4];
const _popGains = <double>[-1, 0, 1, 3, 4, 3, 1, 0, -1, -2];
const _rockGains = <double>[5, 4, 2, -1, -2, 1, 3, 5, 5, 4];
const _classicalGains = <double>[3, 2, 1, 0, 0, 0, 1, 2, 3, 3];
const _vocalGains = <double>[-2, -1, 0, 2, 4, 4, 3, 1, 0, -1];

List<double> equalizerPresetGains(EqualizerPreset preset) {
  return List<double>.from(
    switch (preset) {
      EqualizerPreset.flat => _flatGains,
      EqualizerPreset.bass => _bassGains,
      EqualizerPreset.treble => _trebleGains,
      EqualizerPreset.pop => _popGains,
      EqualizerPreset.rock => _rockGains,
      EqualizerPreset.classical => _classicalGains,
      EqualizerPreset.vocal => _vocalGains,
      EqualizerPreset.custom => _flatGains,
    },
  );
}

double clampEqualizerGain(Object? raw) {
  final value = raw is num ? raw.toDouble() : double.tryParse('$raw');
  return (value ?? 0).clamp(equalizerGainMin, equalizerGainMax).toDouble();
}

List<double> normalizeEqualizerGains(Object? raw) {
  if (raw is! List || raw.length != equalizerFrequencies.length) {
    return equalizerPresetGains(EqualizerPreset.flat);
  }
  return raw.map(clampEqualizerGain).toList(growable: false);
}

bool isEqualizerFlat(List<double> gains) {
  if (gains.length != equalizerFrequencies.length) return true;
  return gains.every((gain) => gain.abs() < 0.05);
}

const double volumeLevelingTargetLufs = -16.0;
const double volumeLevelingTruePeak = -2.0;
const double volumeLevelingLra = 11.0;
const double audioLimiterSamplePeak = 0.95;

List<String> _equalizerBands(List<double> gains) {
  final bands = <String>[];
  for (var i = 0; i < equalizerFrequencies.length; i++) {
    bands.add(
      'equalizer=f=${equalizerFrequencies[i]}:t=o:w=1:g='
      '${clampEqualizerGain(gains[i]).toStringAsFixed(1)}',
    );
  }
  return bands;
}

String buildEqualizerAf(List<double> gains) {
  if (isEqualizerFlat(gains)) return '';
  // mpv 只认识 lavfi 桥接下的 FFmpeg 滤镜；直接写 equalizer=... 会被静默丢弃。
  return 'lavfi=[${_equalizerBands(gains).join(',')}]';
}

/// 实时响度均衡：EBU R128 / ITU-R BS.1770。
///
/// 目标比 Spotify 的 -14 LUFS 略温和，减少安静曲目被过度拉高时的底噪和失真。
/// loudnorm 单遍模式会动态跟踪响度，适合流媒体；CPU 成本高于固定增益。
String buildVolumeLevelingFilter() {
  return 'loudnorm=I=${volumeLevelingTargetLufs.toStringAsFixed(0)}'
      ':TP=${volumeLevelingTruePeak.toStringAsFixed(0)}'
      ':LRA=${volumeLevelingLra.toStringAsFixed(0)}';
}

/// 统一构造播放链路：响度均衡 → 10 段 EQ → 峰值保护。
String buildAudioFilterChain({
  required bool equalizerEnabled,
  required List<double> equalizerGains,
  required bool volumeLevelingEnabled,
}) {
  final filters = <String>[];
  if (volumeLevelingEnabled) {
    filters.add(buildVolumeLevelingFilter());
  }

  var equalizerApplied = false;
  if (equalizerEnabled && !isEqualizerFlat(equalizerGains)) {
    filters.addAll(_equalizerBands(equalizerGains));
    equalizerApplied = true;
  }

  // EQ 可能重新抬高峰值，放在最后兜底；loudnorm 自身已有真峰值限制。
  if (equalizerApplied) {
    filters.add('alimiter=limit=${audioLimiterSamplePeak.toStringAsFixed(2)}');
  }

  if (filters.isEmpty) return '';
  return 'lavfi=[${filters.join(',')}]';
}
