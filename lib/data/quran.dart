/// Fixed facts about the Quran used by the hifz tracker: surah names in
/// Bangla, the number of ayahs in each surah, and where each para (juz)
/// begins.
library;

const surahNames = [
  'আল-ফাতিহা', 'আল-বাকারা', 'আলে ইমরান', 'আন-নিসা', 'আল-মায়িদা', 'আল-আনআম', 'আল-আরাফ', //
  'আল-আনফাল', 'আত-তাওবা', 'ইউনুস', 'হূদ', 'ইউসুফ', 'আর-রাদ', 'ইবরাহীম', 'আল-হিজর', //
  'আন-নাহল', 'বনী ইসরাঈল', 'আল-কাহফ', 'মারইয়াম', 'ত্ব-হা', 'আল-আম্বিয়া', 'আল-হাজ্জ', //
  'আল-মুমিনূন', 'আন-নূর', 'আল-ফুরকান', 'আশ-শুআরা', 'আন-নামল', 'আল-কাসাস', 'আল-আনকাবূত', //
  'আর-রূম', 'লুকমান', 'আস-সাজদা', 'আল-আহযাব', 'সাবা', 'ফাতির', 'ইয়াসীন', 'আস-সাফফাত', //
  'সোয়াদ', 'আয-যুমার', 'আল-মুমিন', 'হা-মীম আস-সাজদা', 'আশ-শূরা', 'আয-যুখরুফ', 'আদ-দুখান', //
  'আল-জাসিয়া', 'আল-আহকাফ', 'মুহাম্মাদ', 'আল-ফাতহ', 'আল-হুজুরাত', 'ক্বাফ', 'আয-যারিয়াত', //
  'আত-তূর', 'আন-নাজম', 'আল-কামার', 'আর-রহমান', 'আল-ওয়াকিআ', 'আল-হাদীদ', 'আল-মুজাদালা', //
  'আল-হাশর', 'আল-মুমতাহিনা', 'আস-সাফ', 'আল-জুমুআ', 'আল-মুনাফিকূন', 'আত-তাগাবুন', //
  'আত-তালাক', 'আত-তাহরীম', 'আল-মুলক', 'আল-কলম', 'আল-হাক্কা', 'আল-মাআরিজ', 'নূহ', 'আল-জিন', //
  'আল-মুযযাম্মিল', 'আল-মুদ্দাসসির', 'আল-কিয়ামা', 'আদ-দাহর', 'আল-মুরসালাত', 'আন-নাবা', //
  'আন-নাযিআত', 'আবাসা', 'আত-তাকভীর', 'আল-ইনফিতার', 'আল-মুতাফফিফীন', 'আল-ইনশিকাক', //
  'আল-বুরূজ', 'আত-তারিক', 'আল-আলা', 'আল-গাশিয়া', 'আল-ফাজর', 'আল-বালাদ', 'আশ-শামস', //
  'আল-লাইল', 'আদ-দুহা', 'আলাম নাশরাহ', 'আত-তীন', 'আল-আলাক', 'আল-কদর', 'আল-বাইয়্যিনা', //
  'আয-যিলযাল', 'আল-আদিয়াত', 'আল-কারিআ', 'আত-তাকাসুর', 'আল-আসর', 'আল-হুমাযা', 'আল-ফীল', //
  'কুরাইশ', 'আল-মাঊন', 'আল-কাওসার', 'আল-কাফিরূন', 'আন-নাসর', 'আল-লাহাব', 'আল-ইখলাস', //
  'আল-ফালাক', 'আন-নাস',
];

const ayahCounts = [
  7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99, 128, 111, 110, 98, 135, //
  112, 78, 118, 64, 77, 227, 93, 88, 69, 60, 34, 30, 73, 54, 45, 83, 182, 88, 75, 85, //
  54, 53, 89, 59, 37, 35, 38, 29, 18, 45, 60, 49, 62, 55, 78, 96, 29, 22, 24, 13, //
  14, 11, 11, 18, 12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42, //
  29, 19, 36, 25, 22, 17, 19, 26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8, 11, //
  11, 8, 3, 9, 5, 4, 7, 3, 6, 3, 5, 4, 5, 6,
];

/// Where each of the 30 paras begins, as (surah, ayah).
const _paraStarts = [
  (1, 1), (2, 142), (2, 253), (3, 93), (4, 24), (4, 148), (5, 83), (6, 111), (7, 88), (8, 41), //
  (9, 93), (11, 6), (12, 53), (15, 1), (17, 1), (18, 75), (21, 1), (23, 1), (25, 21), (27, 56), //
  (29, 46), (33, 31), (36, 28), (39, 32), (41, 47), (46, 1), (51, 31), (58, 1), (67, 1), (78, 1),
];

final List<int> _surahOffsets = () {
  final list = <int>[0];
  for (final c in ayahCounts) {
    list.add(list.last + c);
  }
  return list;
}();

/// 6236.
int get totalAyahs => _surahOffsets.last;

/// Position of an ayah in the whole Quran, from 0.
int ayahIndex(int surah, int ayah) => _surahOffsets[surah - 1] + ayah - 1;

final List<int> _paraOffsets = [for (final (s, a) in _paraStarts) ayahIndex(s, a)];

/// The para (1 to 30) an ayah is in.
int paraOf(int surah, int ayah) {
  final i = ayahIndex(surah, ayah);
  var para = 1;
  for (var p = 0; p < _paraOffsets.length; p++) {
    if (_paraOffsets[p] <= i) para = p + 1;
  }
  return para;
}

/// How many ayahs para [para] (1 to 30) has.
int paraLength(int para) =>
    (para == 30 ? totalAyahs : _paraOffsets[para]) - _paraOffsets[para - 1];

/// Ayah positions (from 0) that belong to para [para].
Iterable<int> paraRange(int para) sync* {
  final end = para == 30 ? totalAyahs : _paraOffsets[para];
  for (var i = _paraOffsets[para - 1]; i < end; i++) {
    yield i;
  }
}

/// Ayah positions (from 0) of a whole surah.
Iterable<int> surahRange(int surah) sync* {
  for (var i = _surahOffsets[surah - 1]; i < _surahOffsets[surah]; i++) {
    yield i;
  }
}
