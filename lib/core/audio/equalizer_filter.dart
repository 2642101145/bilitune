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

/// 统一构造当前可安全使用的播放链路：10 段 EQ。
///
/// M3X 的 media_kit/libmpv 构建无法初始化 `loudnorm` 和 `alimiter`，开启后
/// 会直接报 `Audio filter initialized failed!`。因此当前版本只保留已验证可用
/// 的 `equalizer` 链；音量平衡留到“缓存响度 + 固定增益”方案中再实现。
String buildAudioFilterChain({
  required bool equalizerEnabled,
  required List<double> equalizerGains,
  bool volumeLevelingEnabled = false,
}) {
  // 兼容旧调用：该开关当前不改变音频链，避免历史持久化值导致播放失败。
  if (volumeLevelingEnabled) {
    // no-op
  }
  if (!equalizerEnabled || isEqualizerFlat(equalizerGains)) return '';
  return 'lavfi=[${_equalizerBands(equalizerGains).join(',')}]';
}
