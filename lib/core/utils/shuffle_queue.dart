import 'dart:math';

/// Fisher-Yates 洗牌队列：一轮内每个 ID 恰好出现一次。
///
/// 相比对每首曲做独立 `Random.nextInt()` 抽样，洗牌队列保证：
/// - 一轮内所有曲目都会出现，且只出现一次（不会"某些歌很久不出"）；
/// - 相邻两首不会重复（消除连播同一首）；
/// - [avoidFirst] 让新一轮首曲避开上一轮末曲，消除跨轮边界的相邻重复。
///
/// [exclude] 用于失败链：跳过本轮已确认无法播放的曲目。
List<String> buildShuffleQueue(
  Iterable<String> ids,
  Random random, {
  String? avoidFirst,
  Set<String>? exclude,
}) {
  // 必须 growable：调用方会把待播袋当栈用 removeAt(0)/remove(id) 推进。
  // 之前 toList(growable:false) 导致 "Cannot remove from a fixed-length list"，
  // 随机切歌时 _shuffleQueueIndex 与 playTrack 都会抛 UnsupportedError。
  final bag = ids
      .where((id) => exclude == null || !exclude.contains(id))
      .toList(growable: true);
  if (bag.length < 2) return bag;

  for (var i = bag.length - 1; i > 0; i--) {
    final j = random.nextInt(i + 1);
    final tmp = bag[i];
    bag[i] = bag[j];
    bag[j] = tmp;
  }

  // 跨轮边界：新一轮首曲不能和上一轮末曲相同。
  if (avoidFirst != null && bag.first == avoidFirst) {
    final swap = 1 + random.nextInt(bag.length - 1);
    final tmp = bag[0];
    bag[0] = bag[swap];
    bag[swap] = tmp;
  }
  return bag;
}

/// 两个字符串集合是否相等（忽略顺序），用于检测队列增删。
bool sameStringSet(Set<String> a, Set<String> b) {
  if (a.length != b.length) return false;
  return a.containsAll(b);
}
