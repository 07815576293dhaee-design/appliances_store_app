// This search-key format is shared with the merchant app. Keys are stored in
// searchKeywords and also indexed as full tokens by the catalog gateway.
class AiPhoneCatalogSpecs {
  const AiPhoneCatalogSpecs({
    this.models = const [],
    this.brand,
    this.storageGb,
    this.ramGb,
  });

  final List<String> models;
  final String? brand;
  final int? storageGb;
  final int? ramGb;

  static const keyPrefix = 'catalogspec';
  static const _brands = {
    'سامسونج': 'samsung',
    'سامسونغ': 'samsung',
    'سامسونك': 'samsung',
    'samsung': 'samsung',
    'جالكسي': 'samsung',
    'galaxy': 'samsung',
    'ايفون': 'apple',
    'iphone': 'apple',
    'ابل': 'apple',
    'apple': 'apple',
    'شاومي': 'xiaomi',
    'xiaomi': 'xiaomi',
    'ريدمي': 'xiaomi',
    'redmi': 'xiaomi',
    'بوكو': 'poco',
    'poco': 'poco',
    'هونر': 'honor',
    'honor': 'honor',
    'هواوي': 'huawei',
    'huawei': 'huawei',
    'اوبو': 'oppo',
    'oppo': 'oppo',
    'ريلمي': 'realme',
    'realme': 'realme',
    'تكنو': 'tecno',
    'tecno': 'tecno',
    'انفنكس': 'infinix',
    'infinix': 'infinix',
    'نوكيا': 'nokia',
    'nokia': 'nokia',
    'موتورولا': 'motorola',
    'motorola': 'motorola',
    'فيفو': 'vivo',
    'vivo': 'vivo',
    'بيكسل': 'google',
    'بكسل': 'google',
    'pixel': 'google',
    'google': 'google',
  };

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[\u064B-\u065Fـ]'), '')
      .replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
        final digit = match[0]!.codeUnitAt(0);
        return (digit - (digit >= 0x6f0 ? 0x6f0 : 0x660)).toString();
      })
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static const _ramLabel = r'(?:رام|ram|ذاكره عشوائيه)';
  static final _memory = RegExp(
    r'(?<![a-z0-9])([0-9]{1,4}(?:\.[0-9]+)?)\s*(gb|giga(?:byte)?|tb|جيجا(?:بايت)?|غيغا(?:بايت)?|گيگا(?:بايت)?|تيرا(?:بايت)?)(?![a-z0-9])',
  );
  static final _bareRam =
      RegExp('(?:^|\\s)$_ramLabel\\s*([0-9]{1,3})(?![0-9.])');

  static int? _gb(String value, {bool explicit = false}) {
    final normalized = _normalize(value);
    final match = _memory.firstMatch(normalized);
    final amount = double.tryParse(match?[1] ?? (explicit ? normalized : ''));
    if (amount == null || amount <= 0) return null;
    final unit = match?[2] ?? '';
    final gb = amount * (unit == 'tb' || unit.startsWith('تيرا') ? 1024 : 1);
    return gb <= 4096 && gb == gb.roundToDouble() ? gb.toInt() : null;
  }

  static String? _brand(String value, {bool explicit = false}) {
    final text = _normalize(value).replaceAll(RegExp(r'\bاي\s+فون\b'), 'ايفون');
    for (final word in text.split(RegExp(r'[^a-z\u0621-\u064A]+'))) {
      final brand = _brands[word] ??
          (word.startsWith('ال') ? _brands[word.substring(2)] : null);
      if (brand != null) return brand;
    }
    final namedBrand =
        RegExp(r'(?:^|\s)(?:ماركه|brand)\s+([a-z0-9\u0621-\u064A]{2,24})')
            .firstMatch(text)?[1];
    final brandText = explicit ? text : namedBrand;
    final compact =
        brandText?.replaceAll(RegExp(r'[^a-z0-9\u0621-\u064A]'), '');
    return compact != null && compact.isNotEmpty && compact.length <= 24
        ? compact
        : null;
  }

  static List<String> _models(String value) {
    var text = _normalize(value);
    text = text.replaceAllMapped(RegExp(r'\bsm\s+(?=[a-z]\d)'), (_) => 'sm-');
    text = text.replaceAll(_memory, ' ');
    final matches = <String>{};
    final apple = RegExp(
      r'(?:iphone|ايفون|اي فون)\s*([0-9]{1,2})(?![0-9])(?:\s+(pro max|برو ماكس|promax|بروماكس|pro|برو|plus|بلس|mini|ميني|air|اير|e))?',
    );
    for (final match in apple.allMatches(text)) {
      final suffix = {
            'برو ماكس': 'promax',
            'بروماكس': 'promax',
            'برو': 'pro',
            'بلس': 'plus',
            'ميني': 'mini',
            'اير': 'air',
          }[match[2]] ??
          (match[2] ?? '').replaceAll(' ', '');
      matches.add('iphone${match[1]}$suffix');
    }
    text = text.replaceAll(apple, ' ');
    for (final match
        in RegExp(r'[a-z0-9]+(?:[-_][a-z0-9]+)*').allMatches(text)) {
      final code = match[0]!.replaceAll(RegExp('[-_]'), '');
      if (code.length >= 2 &&
          code.length <= 32 &&
          RegExp('[a-z]').hasMatch(code) &&
          RegExp('[0-9]').hasMatch(code) &&
          !RegExp(r'^\d+(?:g|w|mah|mp|hz)$').hasMatch(code)) {
        matches.add(code);
      }
    }
    return matches.take(4).toList();
  }

  factory AiPhoneCatalogSpecs.fromText(String value) {
    final text = _normalize(value);
    int? ram;
    int? storage;
    var previousEnd = 0;
    for (final match in _memory.allMatches(text)) {
      final before = text.substring(previousEnd, match.start);
      final after = text.substring(match.end);
      final gb = _gb(match[0]!);
      final ramSuffix =
          RegExp('^\\s*$_ramLabel(?![a-z\\u0621-\\u064A])').firstMatch(after);
      final hasRamSuffix = ramSuffix != null &&
          ((gb != null && gb < 32) ||
              !RegExp(r'^\s*[0-9]').hasMatch(after.substring(ramSuffix.end)));
      final isRam = RegExp('$_ramLabel\\s*\$').hasMatch(before) || hasRamSuffix;
      if (isRam) {
        ram = gb;
      } else if (gb != null &&
          (gb >= 32 ||
              RegExp(r'(?:داخليه|تخزين|storage|rom)\s*$').hasMatch(before))) {
        storage = gb;
      }
      previousEnd = match.end + (hasRamSuffix ? ramSuffix.end : 0);
    }
    ram ??= int.tryParse(_bareRam.firstMatch(text)?[1] ?? '');
    final memoryPair =
        RegExp(r'\b([0-9]{1,2})\s*[/+]\s*([0-9]{2,4})\b').firstMatch(text);
    if (memoryPair != null) {
      final pairRam = int.parse(memoryPair[1]!);
      final pairStorage = int.parse(memoryPair[2]!);
      if (pairRam > 0 &&
          pairRam <= 32 &&
          pairStorage >= 32 &&
          pairStorage <= 4096) {
        ram ??= pairRam;
        storage ??= pairStorage;
      }
    }
    return AiPhoneCatalogSpecs(
      models: _models(text),
      brand: _brand(text),
      storageGb: storage,
      ramGb: ram,
    );
  }

  factory AiPhoneCatalogSpecs.fromOffer(Map<String, dynamic> offer) {
    final title =
        (offer['toolName'] ?? offer['partName'] ?? offer['title'] ?? '')
            .toString();
    final fromTitle = AiPhoneCatalogSpecs.fromText(title);
    final fromDetails =
        AiPhoneCatalogSpecs.fromText((offer['details'] ?? '').toString());
    return AiPhoneCatalogSpecs(
      models: {
        ..._models((offer['model'] ?? '').toString()),
        ...fromTitle.models
      }.toList(),
      brand: _brand((offer['brand'] ?? '').toString(), explicit: true) ??
          fromTitle.brand,
      storageGb: _gb(
              (offer['internalStorage'] ?? offer['capacity'] ?? '').toString(),
              explicit: true) ??
          fromTitle.storageGb ??
          fromDetails.storageGb,
      ramGb: _gb((offer['ram'] ?? '').toString(), explicit: true) ??
          fromTitle.ramGb ??
          fromDetails.ramGb,
    );
  }

  bool get hasSpecs => models.isNotEmpty || storageGb != null || ramGb != null;

  String _key(String? model, String? make, int? storage, int? ram) {
    String field(String tag, String? value) => value == null
        ? ''
        : '$tag${value.length.toString().padLeft(2, '0')}$value';
    return '$keyPrefix${field('m', model)}${field('b', make)}'
        '${field('s', storage?.toString())}${field('r', ram?.toString())}';
  }

  String? get exactKey =>
      hasSpecs ? _key(models.firstOrNull, brand, storageGb, ramGb) : null;

  List<String> get indexedKeys => [
        for (final model in {null, ...models})
          for (final make in {null, brand})
            for (final storage in {null, storageGb})
              for (final ram in {null, ramGb})
                if (model != null || storage != null || ram != null)
                  _key(model, make, storage, ram),
      ];

  bool matches(AiPhoneCatalogSpecs offer) =>
      (models.isEmpty || offer.models.contains(models.first)) &&
      (brand == null || offer.brand == brand) &&
      (storageGb == null || offer.storageGb == storageGb) &&
      (ramGb == null || offer.ramGb == ramGb);
}
