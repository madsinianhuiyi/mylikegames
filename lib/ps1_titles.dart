import 'package:path/path.dart' as path;

// Title spellings only, adapted from the PS1 subset of the Xperia Play index.
// See assets/licenses/SOURCES.txt. These entries never create a playable card.
const _titles = <List<String>>[
  ["古惑狼", "Crash Bandicoot"],
  ["PS西游记", "SAIYUKI Journey West", "西游记"],
  ["天诛 忍凯旋", "Tenchu: Shinobi Gaisen"],
  ["射雕英雄传"],
  ["沉默的爆破手", "Syphon Filter", "虹吸战士"],
  ["生化危机2", "Resident Evil 2"],
  ["阿兰多拉", "Alundra"],
  ["MortalKombat", "Mortal Kombat"],
  ["古惑狼赛车", "Crash Team Racing"],
  ["杀掳夜魔2", "Nightmare Creatures II"],
  ["油轮格斗", "Crisis Beat"],
  ["洛克人X5", "Mega Man X5", "Rockman X5"],
  ["三国无双", "Dynasty Warriors"],
  ["古惑狼2", "Crash Bandicoot 2: Cortex Strikes Back", "Crash Bandicoot 2"],
  ["古惑狼3", "Crash Bandicoot: Warped", "Crash Bandicoot 3 Warped"],
  ["古惑狼系列", "Crash Bandicoot"],
  ["古惑狼迷你游戏大集合", "Crash Bash"],
  ["大力神", "Hercules"],
  ["天诛2", "Tenchu 2: Birth of the Stealth Assassins"],
  ["寄生前夜", "Parasite Eve"],
  ["小丑奇兵", "Pandemonium!"],
  ["山脊赛车4", "R4 Ridge Racer Type 4", "Ridge Racer Type 4"],
  ["拳皇-99", "The King of Fighters '99", "拳皇 99", "KOF 99"],
  ["放浪冒险谭", "Vagrant Story"],
  ["柯南三人的名推理"],
  ["泡泡龙4", "Puzzle Bobble 4"],
  ["生化危机3", "Resident Evil 3: Nemesis", "Resident Evil 3"],
  ["生或死", "Dead or Alive"],
  ["魂斗罗进化无限生命版"],
  ["2Xtreme"],
  ["酷板 2", "Cool Boarders 2"],
  ["酷板 3", "Cool Boarders 3"],
  ["酷板", "Cool Boarders"],
  ["DESTREGA"],
  ["Destruction Derby"],
  ["大众高尔夫 2", "Hot Shots Golf 2", "Everybody's Golf 2"],
  ["International Track & Field"],
  ["Jet Moto 2"],
  ["Jet Moto"],
  ["跳跃闪电 2", "Jumping Flash! 2"],
  ["跳跃闪电", "Jumping Flash!"],
  ["中世纪", "MediEvil"],
  ["Motor Toon Grand Prix"],
  ["Rally Cross"],
  ["三国志 IV", "Romance of the Three Kingdoms IV: Wall of Fire"],
  ["沉默的爆破手 2", "Syphon Filter 2", "虹吸战士 2"],
  ["沉默的爆破手 3", "Syphon Filter 3", "虹吸战士 3"],
  ["铁拳", "Tekken"],
  ["烈火战车 2", "Twisted Metal 2"],
  ["烈火战车", "Twisted Metal"],
  ["Warhawk"],
  ["荒野兵器", "Wild Arms"],
  ["反重力赛车", "WipEout"],
  ["虫虫危机", "A Bug's Life"],
  ["All Star Boxing"],
  ["Atlantis"],
  ["Bishi Bashi Special"],
  ["Championship Bass"],
  ["车手", "Driver"],
  ["G-Police"],
  ["格兰蒂亚", "Grandia"],
  ["罪恶装备", "Guilty Gear"],
  ["Jet Rider 2"],
  ["Jet Rider"],
  ["Kula World"],
  ["Kurushi Final", "I.Q Final"],
  ["Mickey's Wild Adventure"],
  ["Miracle Space Race"],
  ["Monsters Inc Scare Island"],
  ["Oddworld: Abe's Exoddus"],
  ["Oddworld: Abe's Oddysee"],
  ["雷曼 2", "Rayman 2"],
  ["雷曼", "Rayman"],
  ["寂静岭", "Silent Hill"],
  ["Sorcerer's Maze"],
  ["Super Slammin Dodgeball"],
  ["The Little Mermaid II"],
  ["主题医院", "Theme Hospital"],
  ["玩具总动员 2", "Toy Story 2"],
  ["Toy Story Racer"],
  ["XS Airboat Racing"],
  ["Adi's Gift"],
  ["妖精战士", "Arc the Lad"],
  ["Bealphareth"],
  ["Both Are So Messed Up"],
  ["Crime Crackers"],
  ["Depth", "Fluid"],
  ["Devil Dice", "骰子恶魔"],
  ["Dig Here! Pukka"],
  ["Gekisou Toma Runner"],
  ["Good Luck Morikawa-kun No. 2"],
  ["Gunner's Heaven"],
  ["I.Q Intelligent Qube"],
  ["Magical Dice Kids"],
  ["Motor Toon Grand Prix 2 USA Edition"],
  ["Pane Kit"],
  ["Philosoma"],
  ["波波罗克罗伊斯物语", "PoPoLoCrois Monogatari"],
  ["Poporogu"],
  ["Rapid Racer"],
  ["Tiny Bullets"],
  ["荒野兵器 2", "Wild Arms 2", "Wild Arms 2nd Ignition"],
  ["洞窟物语", "Cave Story"],
];

final _symbols = RegExp(r'[^a-z0-9㐀-鿿]');
String _key(String s) => s.toLowerCase().replaceAll(_symbols, '');
final _lookup = _index();
Map<String, List<String>> _index() {
  final table = <String, List<String>>{};
  for (final row in _titles) {
    for (final name in row) {
      // A bare title takes precedence over a collection with the same alias.
      table.putIfAbsent(_key(name), () => row);
    }
  }
  return table;
}

final _suffix = RegExp(r'\s*(?:\([^()]*\)|\[[^\[\]]*\])\s*$');
final _disc = RegExp(r'(?:disc|disk|cd|光盘)\s*([0-9]+)\b', caseSensitive: false);

/// Never infer a title by substring. Keep disc numbers distinct on the shelf.
({String title, List<String> names})? identifyPs1(String filename) {
  var stem = path.basenameWithoutExtension(filename);
  final disc = _disc.firstMatch(stem)?.group(1);
  List<String>? match;
  while (stem.isNotEmpty) {
    match = _lookup[_key(stem)];
    if (match != null) break;
    final shorter = stem.replaceFirst(_suffix, '');
    if (shorter == stem) break;
    stem = shorter;
  }
  if (match == null && disc != null) {
    match = _lookup[_key(stem.replaceFirst(_disc, ''))];
  }
  if (match == null) return null;
  final title = disc == null ? match.first : '${match.first} · 第 $disc 碟';
  return (title: title, names: [filename, ...match]);
}
