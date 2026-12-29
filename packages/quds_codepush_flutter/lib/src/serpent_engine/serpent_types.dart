import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Scale pattern styles rendered procedurally along the continuous spline mesh.
class ScalePattern {
  static const String scales = 'scales';
  static const String diamond = 'diamond';
  static const String banded = 'banded';
  static const String spotted = 'spotted';
  static const String striped = 'striped';
  static const String iridescent = 'iridescent';
}

/// 10 active special abilities for playable snakes.
class SerpentAbilityId {
  static const String venomStrike = 'venom_strike';
  static const String rapidSurge = 'rapid_surge';
  static const String camouflage = 'camouflage';
  static const String thermalVision = 'thermal_vision';
  static const String constriction = 'constriction';
  static const String scaleArmor = 'scale_armor';
  static const String regeneration = 'regeneration';
  static const String predatorSense = 'predator_sense';
  static const String hydroDive = 'hydro_dive';
  static const String intimidation = 'intimidation';

  static const List<String> all = [
    venomStrike,
    rapidSurge,
    camouflage,
    thermalVision,
    constriction,
    scaleArmor,
    regeneration,
    predatorSense,
    hydroDive,
    intimidation,
  ];
}

/// Data-driven configuration for 26 playable snake species (20 real-world + 6 prehistoric/legendary).
class SnakeSpeciesSpec {
  const SnakeSpeciesSpec({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.family,
    required this.primaryColor,
    required this.secondaryColor,
    required this.bellyColor,
    required this.eyeColor,
    required this.pattern,
    required this.maxLength,
    required this.speed,
    required this.agility,
    required this.health,
    required this.venom,
    required this.bite,
    required this.constriction,
    required this.energy,
    required this.camouflage,
    required this.envResist,
    required this.specialAbility,
    this.hasHood = false,
    this.hasRattle = false,
    this.isLegendary = false,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String family; // venomous, constrictor, aquatic, arboreal, desert, prehistoric, legendary
  final Color primaryColor;
  final Color secondaryColor;
  final Color bellyColor;
  final Color eyeColor;
  final String pattern;
  final double maxLength;
  final double speed;
  final double agility;
  final double health;
  final double venom;
  final double bite;
  final double constriction;
  final double energy;
  final double camouflage;
  final double envResist;
  final String specialAbility;
  final bool hasHood;
  final bool hasRattle;
  final bool isLegendary;

  static const List<SnakeSpeciesSpec> catalog = [
    SnakeSpeciesSpec(id: 'emerald_viper', nameEn: 'Emerald Forest Viper', nameAr: 'أفعى الغابة الزمردية', family: 'venomous', primaryColor: Color(0xFF15803D), secondaryColor: Color(0xFF86EFAC), bellyColor: Color(0xFFDCFCE7), eyeColor: Color(0xFFFACC15), pattern: ScalePattern.diamond, maxLength: 320, speed: 155, agility: 0.90, health: 110, venom: 48, bite: 22, constriction: 18, energy: 100, camouflage: 0.78, envResist: 0.65, specialAbility: SerpentAbilityId.venomStrike),
    SnakeSpeciesSpec(id: 'king_cobra', nameEn: 'King Cobra', nameAr: 'الكوبرا الملكية', family: 'venomous', primaryColor: Color(0xFF3F3F46), secondaryColor: Color(0xFFD97706), bellyColor: Color(0xFFFEF3C7), eyeColor: Color(0xFFF59E0B), pattern: ScalePattern.banded, maxLength: 480, speed: 168, agility: 0.88, health: 145, venom: 82, bite: 34, constriction: 28, energy: 118, camouflage: 0.62, envResist: 0.72, specialAbility: SerpentAbilityId.intimidation, hasHood: true),
    SnakeSpeciesSpec(id: 'retic_python', nameEn: 'Reticulated Python', nameAr: 'الأصلة الشبكية', family: 'constrictor', primaryColor: Color(0xFF78350F), secondaryColor: Color(0xFFFBBF24), bellyColor: Color(0xFFFEF9C3), eyeColor: Color(0xFFFB923C), pattern: ScalePattern.diamond, maxLength: 680, speed: 138, agility: 0.78, health: 210, venom: 0, bite: 38, constriction: 84, energy: 130, camouflage: 0.72, envResist: 0.78, specialAbility: SerpentAbilityId.constriction),
    SnakeSpeciesSpec(id: 'green_anaconda', nameEn: 'Green Anaconda', nameAr: 'الأناكوندا الخضراء', family: 'constrictor', primaryColor: Color(0xFF365314), secondaryColor: Color(0xFF1A2E05), bellyColor: Color(0xFFD9F99D), eyeColor: Color(0xFFFACC15), pattern: ScalePattern.spotted, maxLength: 780, speed: 132, agility: 0.74, health: 260, venom: 0, bite: 44, constriction: 95, energy: 140, camouflage: 0.76, envResist: 0.85, specialAbility: SerpentAbilityId.hydroDive),
    SnakeSpeciesSpec(id: 'gaboon_viper', nameEn: 'Gaboon Viper', nameAr: 'أفعى الغابون', family: 'venomous', primaryColor: Color(0xFF57534E), secondaryColor: Color(0xFFC2410C), bellyColor: Color(0xFFE7E5E4), eyeColor: Color(0xFFEF4444), pattern: ScalePattern.diamond, maxLength: 360, speed: 142, agility: 0.84, health: 155, venom: 86, bite: 42, constriction: 24, energy: 108, camouflage: 0.92, envResist: 0.76, specialAbility: SerpentAbilityId.camouflage),
    SnakeSpeciesSpec(id: 'black_mamba', nameEn: 'Black Mamba', nameAr: 'المامبا السوداء', family: 'venomous', primaryColor: Color(0xFF27272A), secondaryColor: Color(0xFF71717A), bellyColor: Color(0xFFD4D4D8), eyeColor: Color(0xFFEF4444), pattern: ScalePattern.scales, maxLength: 440, speed: 220, agility: 0.98, health: 130, venom: 92, bite: 36, constriction: 20, energy: 135, camouflage: 0.68, envResist: 0.74, specialAbility: SerpentAbilityId.rapidSurge),
    SnakeSpeciesSpec(id: 'diamondback_rattle', nameEn: 'Diamondback Rattlesnake', nameAr: 'الأفعى المجلجلة الماسية', family: 'desert', primaryColor: Color(0xFF92400E), secondaryColor: Color(0xFFFDE68A), bellyColor: Color(0xFFFEF3C7), eyeColor: Color(0xFFF97316), pattern: ScalePattern.diamond, maxLength: 380, speed: 156, agility: 0.86, health: 140, venom: 78, bite: 34, constriction: 22, energy: 112, camouflage: 0.82, envResist: 0.88, specialAbility: SerpentAbilityId.thermalVision, hasRattle: true),
    SnakeSpeciesSpec(id: 'king_snake', nameEn: 'California King Snake', nameAr: 'ثعبان الملك', family: 'constrictor', primaryColor: Color(0xFF18181B), secondaryColor: Color(0xFFF8FAFC), bellyColor: Color(0xFFE2E8F0), eyeColor: Color(0xFF38BDF8), pattern: ScalePattern.banded, maxLength: 350, speed: 162, agility: 0.90, health: 150, venom: 12, bite: 30, constriction: 64, energy: 115, camouflage: 0.65, envResist: 0.92, specialAbility: SerpentAbilityId.scaleArmor),
    SnakeSpeciesSpec(id: 'coral_snake', nameEn: 'Eastern Coral Snake', nameAr: 'الأفعى المرجانية', family: 'venomous', primaryColor: Color(0xFFDC2626), secondaryColor: Color(0xFFFACC15), bellyColor: Color(0xFF18181B), eyeColor: Color(0xFFFEF08A), pattern: ScalePattern.banded, maxLength: 290, speed: 165, agility: 0.93, health: 105, venom: 90, bite: 26, constriction: 15, energy: 112, camouflage: 0.52, envResist: 0.70, specialAbility: SerpentAbilityId.venomStrike),
    SnakeSpeciesSpec(id: 'emerald_boa', nameEn: 'Emerald Tree Boa', nameAr: 'بواء الشجر الزمردية', family: 'arboreal', primaryColor: Color(0xFF059669), secondaryColor: Color(0xFFECFDF5), bellyColor: Color(0xFFFEF08A), eyeColor: Color(0xFFFACC15), pattern: ScalePattern.spotted, maxLength: 420, speed: 154, agility: 0.94, health: 148, venom: 0, bite: 32, constriction: 74, energy: 118, camouflage: 0.90, envResist: 0.74, specialAbility: SerpentAbilityId.thermalVision),
    SnakeSpeciesSpec(id: 'sea_krait', nameEn: 'Banded Sea Snake', nameAr: 'أفعى البحر المخططة', family: 'aquatic', primaryColor: Color(0xFF0369A1), secondaryColor: Color(0xFF0F172A), bellyColor: Color(0xFFE0F2FE), eyeColor: Color(0xFF38BDF8), pattern: ScalePattern.banded, maxLength: 360, speed: 174, agility: 0.94, health: 132, venom: 88, bite: 28, constriction: 22, energy: 126, camouflage: 0.74, envResist: 0.88, specialAbility: SerpentAbilityId.hydroDive),
    SnakeSpeciesSpec(id: 'horned_desert', nameEn: 'Desert Horned Viper', nameAr: 'أفعى الصحراء ذات القرون', family: 'desert', primaryColor: Color(0xFFD97706), secondaryColor: Color(0xFF78350F), bellyColor: Color(0xFFFEF3C7), eyeColor: Color(0xFFF59E0B), pattern: ScalePattern.spotted, maxLength: 310, speed: 166, agility: 0.92, health: 124, venom: 72, bite: 28, constriction: 18, energy: 114, camouflage: 0.94, envResist: 0.95, specialAbility: SerpentAbilityId.camouflage),
    SnakeSpeciesSpec(id: 'paradise_tree', nameEn: 'Paradise Flying Snake', nameAr: 'ثعبان الجنة الشجري', family: 'arboreal', primaryColor: Color(0xFF16A34A), secondaryColor: Color(0xFFEF4444), bellyColor: Color(0xFFBBF7D0), eyeColor: Color(0xFFFDE047), pattern: ScalePattern.spotted, maxLength: 340, speed: 196, agility: 0.98, health: 118, venom: 34, bite: 24, constriction: 24, energy: 132, camouflage: 0.84, envResist: 0.72, specialAbility: SerpentAbilityId.rapidSurge),
    SnakeSpeciesSpec(id: 'inland_taipan', nameEn: 'Inland Taipan', nameAr: 'تايبان الصحراء القاتل', family: 'venomous', primaryColor: Color(0xFFA16207), secondaryColor: Color(0xFF422006), bellyColor: Color(0xFFFEF08A), eyeColor: Color(0xFFEF4444), pattern: ScalePattern.scales, maxLength: 390, speed: 188, agility: 0.92, health: 140, venom: 99, bite: 38, constriction: 20, energy: 125, camouflage: 0.80, envResist: 0.86, specialAbility: SerpentAbilityId.venomStrike),
    SnakeSpeciesSpec(id: 'boomslang', nameEn: 'Emerald Boomslang', nameAr: 'بومسلانغ الشجري', family: 'arboreal', primaryColor: Color(0xFF22C55E), secondaryColor: Color(0xFF14532D), bellyColor: Color(0xFFDCFCE7), eyeColor: Color(0xFF22D3EE), pattern: ScalePattern.scales, maxLength: 360, speed: 180, agility: 0.95, health: 126, venom: 84, bite: 30, constriction: 22, energy: 122, camouflage: 0.88, envResist: 0.74, specialAbility: SerpentAbilityId.predatorSense),
    SnakeSpeciesSpec(id: 'bushmaster', nameEn: 'Jungle Bushmaster', nameAr: 'سيّد الأدغال السام', family: 'venomous', primaryColor: Color(0xFFB45309), secondaryColor: Color(0xFF292524), bellyColor: Color(0xFFFDE68A), eyeColor: Color(0xFFF97316), pattern: ScalePattern.diamond, maxLength: 460, speed: 160, agility: 0.85, health: 175, venom: 88, bite: 44, constriction: 34, energy: 124, camouflage: 0.84, envResist: 0.82, specialAbility: SerpentAbilityId.predatorSense),
    SnakeSpeciesSpec(id: 'sidewinder', nameEn: 'Dune Sidewinder', nameAr: 'أفعى الكثبان الجانبية', family: 'desert', primaryColor: Color(0xFFC29B61), secondaryColor: Color(0xFF785A32), bellyColor: Color(0xFFFEF9C3), eyeColor: Color(0xFFF59E0B), pattern: ScalePattern.spotted, maxLength: 300, speed: 202, agility: 0.97, health: 118, venom: 64, bite: 26, constriction: 18, energy: 128, camouflage: 0.92, envResist: 0.94, specialAbility: SerpentAbilityId.rapidSurge, hasRattle: true),
    SnakeSpeciesSpec(id: 'blood_python', nameEn: 'Crimson Blood Python', nameAr: 'الأصلة القرمزية', family: 'constrictor', primaryColor: Color(0xFF991B1B), secondaryColor: Color(0xFFF59E0B), bellyColor: Color(0xFFFEE2E2), eyeColor: Color(0xFFFACC15), pattern: ScalePattern.spotted, maxLength: 520, speed: 144, agility: 0.80, health: 225, venom: 0, bite: 42, constriction: 88, energy: 132, camouflage: 0.70, envResist: 0.80, specialAbility: SerpentAbilityId.scaleArmor),
    SnakeSpeciesSpec(id: 'blue_malayan', nameEn: 'Blue Coral Viper', nameAr: 'الأفعى الزرقاء النادرة', family: 'venomous', primaryColor: Color(0xFF1D4ED8), secondaryColor: Color(0xFFEF4444), bellyColor: Color(0xFFDBEAFE), eyeColor: Color(0xFF38BDF8), pattern: ScalePattern.striped, maxLength: 370, speed: 178, agility: 0.93, health: 138, venom: 94, bite: 34, constriction: 22, energy: 128, camouflage: 0.64, envResist: 0.78, specialAbility: SerpentAbilityId.venomStrike),
    SnakeSpeciesSpec(id: 'rainbow_boa', nameEn: 'Iridescent Rainbow Boa', nameAr: 'بواء قوس قزح المتلألئة', family: 'constrictor', primaryColor: Color(0xFF9A3412), secondaryColor: Color(0xFF38BDF8), bellyColor: Color(0xFFFFEDD5), eyeColor: Color(0xFF22D3EE), pattern: ScalePattern.iridescent, maxLength: 480, speed: 158, agility: 0.88, health: 185, venom: 0, bite: 36, constriction: 80, energy: 136, camouflage: 0.78, envResist: 0.84, specialAbility: SerpentAbilityId.regeneration),
    // 21–26: Prehistoric & Legendary Species
    SnakeSpeciesSpec(id: 'titanoboa', nameEn: 'Titanoboa Prehistoric', nameAr: 'تايتانوبوا ما قبل التاريخ', family: 'prehistoric', primaryColor: Color(0xFF1E3A2F), secondaryColor: Color(0xFFF59E0B), bellyColor: Color(0xFFD1FAE5), eyeColor: Color(0xFFFACC15), pattern: ScalePattern.diamond, maxLength: 1050, speed: 162, agility: 0.82, health: 360, venom: 20, bite: 66, constriction: 120, energy: 165, camouflage: 0.74, envResist: 0.92, specialAbility: SerpentAbilityId.constriction, isLegendary: true),
    SnakeSpeciesSpec(id: 'gigantophis', nameEn: 'Gigantophis Prime', nameAr: 'جيغانتوفيس العملاقة', family: 'prehistoric', primaryColor: Color(0xFF44403C), secondaryColor: Color(0xFFEAB308), bellyColor: Color(0xFFE7E5E4), eyeColor: Color(0xFFFB923C), pattern: ScalePattern.banded, maxLength: 960, speed: 168, agility: 0.85, health: 330, venom: 35, bite: 62, constriction: 112, energy: 160, camouflage: 0.76, envResist: 0.90, specialAbility: SerpentAbilityId.scaleArmor, isLegendary: true),
    SnakeSpeciesSpec(id: 'frost_wyrm', nameEn: 'Jörmungandr Frost-Wyrm', nameAr: 'تنين الصقيع الأسطوري', family: 'legendary', primaryColor: Color(0xFF0284C7), secondaryColor: Color(0xFFE0F2FE), bellyColor: Color(0xFFBAE6FD), eyeColor: Color(0xFF00F5FF), pattern: ScalePattern.iridescent, maxLength: 1100, speed: 192, agility: 0.92, health: 390, venom: 96, bite: 72, constriction: 105, energy: 190, camouflage: 0.82, envResist: 0.98, specialAbility: SerpentAbilityId.hydroDive, hasHood: true, isLegendary: true),
    SnakeSpeciesSpec(id: 'magma_basilisk', nameEn: 'Volcanic Magma Basilisk', nameAr: 'باسيليسك الحمم البركانية', family: 'legendary', primaryColor: Color(0xFF450A0A), secondaryColor: Color(0xFFF97316), bellyColor: Color(0xFFFEF08A), eyeColor: Color(0xFFFACC15), pattern: ScalePattern.diamond, maxLength: 980, speed: 196, agility: 0.90, health: 375, venom: 110, bite: 78, constriction: 96, energy: 195, camouflage: 0.70, envResist: 0.99, specialAbility: SerpentAbilityId.intimidation, hasHood: true, isLegendary: true),
    SnakeSpeciesSpec(id: 'quetzal_serpent', nameEn: 'Quetzal Solar Serpent', nameAr: 'أفعى الشمس المجنّحة', family: 'legendary', primaryColor: Color(0xFF10B981), secondaryColor: Color(0xFFFACC15), bellyColor: Color(0xFFFEF9C3), eyeColor: Color(0xFF38BDF8), pattern: ScalePattern.iridescent, maxLength: 1020, speed: 215, agility: 0.96, health: 365, venom: 98, bite: 70, constriction: 98, energy: 210, camouflage: 0.88, envResist: 0.96, specialAbility: SerpentAbilityId.regeneration, hasHood: true, isLegendary: true),
    SnakeSpeciesSpec(id: 'celestial_leviathan', nameEn: 'Celestial Apex Leviathan', nameAr: 'لوياثان النجوم الأسطوري', family: 'legendary', primaryColor: Color(0xFF312E81), secondaryColor: Color(0xFF00F5FF), bellyColor: Color(0xFFE0E7FF), eyeColor: Color(0xFFFACC15), pattern: ScalePattern.iridescent, maxLength: 1200, speed: 228, agility: 0.98, health: 440, venom: 120, bite: 86, constriction: 125, energy: 230, camouflage: 0.92, envResist: 1.0, specialAbility: SerpentAbilityId.thermalVision, hasHood: true, isLegendary: true),
  ];

  static SnakeSpeciesSpec resolve(String id) {
    for (final s in catalog) {
      if (s.id == id) return s;
    }
    return catalog.first;
  }
}

/// 15 diverse natural & fantasy environments with unique weather, temp, water & prey.
class SerpentEnvSpec {
  const SerpentEnvSpec({
    required this.index,
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.groundA,
    required this.groundB,
    required this.foliageColor,
    required this.rockColor,
    required this.waterColor,
    required this.weather, // clear, rain, dust, fog, snow, ash
    required this.ambientTempC,
    required this.waterCount,
    required this.bushCount,
    required this.rockCount,
    required this.preyDensity,
    required this.predatorCount,
  });

  final int index;
  final String id;
  final String nameEn;
  final String nameAr;
  final Color groundA;
  final Color groundB;
  final Color foliageColor;
  final Color rockColor;
  final Color waterColor;
  final String weather;
  final double ambientTempC;
  final int waterCount;
  final int bushCount;
  final int rockCount;
  final int preyDensity;
  final int predatorCount;

  static const List<SerpentEnvSpec> catalog = [
    SerpentEnvSpec(index: 0, id: 'jungle', nameEn: 'Tropical Jungle', nameAr: 'الأدغال الاستوائية', groundA: Color(0xFF143522), groundB: Color(0xFF0E2618), foliageColor: Color(0xFF15803D), rockColor: Color(0xFF475569), waterColor: Color(0xFF0284C7), weather: 'rain', ambientTempC: 29, waterCount: 4, bushCount: 28, rockCount: 14, preyDensity: 28, predatorCount: 4),
    SerpentEnvSpec(index: 1, id: 'desert', nameEn: 'Scorching Desert', nameAr: 'الصحراء الحارقة', groundA: Color(0xFF8C6239), groundB: Color(0xFF6B4724), foliageColor: Color(0xFF4D7C0F), rockColor: Color(0xFF78350F), waterColor: Color(0xFF0EA5E9), weather: 'dust', ambientTempC: 44, waterCount: 2, bushCount: 10, rockCount: 22, preyDensity: 22, predatorCount: 5),
    SerpentEnvSpec(index: 2, id: 'grassland', nameEn: 'Savanna Grassland', nameAr: 'السهول والمراعي', groundA: Color(0xFF365314), groundB: Color(0xFF283E10), foliageColor: Color(0xFF65A30D), rockColor: Color(0xFF57534E), waterColor: Color(0xFF0369A1), weather: 'clear', ambientTempC: 27, waterCount: 3, bushCount: 24, rockCount: 12, preyDensity: 30, predatorCount: 5),
    SerpentEnvSpec(index: 3, id: 'swamp', nameEn: 'Misty Swamp', nameAr: 'المستنقع الضبابي', groundA: Color(0xFF1A2E22), groundB: Color(0xFF101F16), foliageColor: Color(0xFF166534), rockColor: Color(0xFF3F3F46), waterColor: Color(0xFF0F766E), weather: 'fog', ambientTempC: 25, waterCount: 7, bushCount: 24, rockCount: 12, preyDensity: 28, predatorCount: 6),
    SerpentEnvSpec(index: 4, id: 'river', nameEn: 'Emerald River', nameAr: 'النهر الزمردي', groundA: Color(0xFF1E3A2A), groundB: Color(0xFF14291E), foliageColor: Color(0xFF15803D), rockColor: Color(0xFF64748B), waterColor: Color(0xFF0284C7), weather: 'clear', ambientTempC: 23, waterCount: 8, bushCount: 20, rockCount: 16, preyDensity: 30, predatorCount: 5),
    SerpentEnvSpec(index: 5, id: 'lake', nameEn: 'Crystal Lake', nameAr: 'البحيرة الكريستالية', groundA: Color(0xFF1B332E), groundB: Color(0xFF112320), foliageColor: Color(0xFF0D9488), rockColor: Color(0xFF475569), waterColor: Color(0xFF0EA5E9), weather: 'rain', ambientTempC: 21, waterCount: 9, bushCount: 18, rockCount: 14, preyDensity: 32, predatorCount: 5),
    SerpentEnvSpec(index: 6, id: 'mountain', nameEn: 'Highland Mountains', nameAr: 'المرتفعات الجبلية', groundA: Color(0xFF334155), groundB: Color(0xFF1E293B), foliageColor: Color(0xFF3F6212), rockColor: Color(0xFF64748B), waterColor: Color(0xFF0369A1), weather: 'fog', ambientTempC: 11, waterCount: 2, bushCount: 14, rockCount: 28, preyDensity: 24, predatorCount: 6),
    SerpentEnvSpec(index: 7, id: 'caves', nameEn: 'Rocky Caves', nameAr: 'الكهوف الصخرية', groundA: Color(0xFF1C1917), groundB: Color(0xFF0C0A09), foliageColor: Color(0xFF0D9488), rockColor: Color(0xFF57534E), waterColor: Color(0xFF0E7490), weather: 'fog', ambientTempC: 15, waterCount: 4, bushCount: 10, rockCount: 30, preyDensity: 22, predatorCount: 6),
    SerpentEnvSpec(index: 8, id: 'forest', nameEn: 'Temperate Forest', nameAr: 'الغابة الكثيفة', groundA: Color(0xFF1C3520), groundB: Color(0xFF122416), foliageColor: Color(0xFF16A34A), rockColor: Color(0xFF52525B), waterColor: Color(0xFF0284C7), weather: 'rain', ambientTempC: 20, waterCount: 4, bushCount: 30, rockCount: 16, preyDensity: 30, predatorCount: 5),
    SerpentEnvSpec(index: 9, id: 'farms', nameEn: 'Abandoned Farms', nameAr: 'المزارع المهجورة', groundA: Color(0xFF4B3D26), groundB: Color(0xFF332818), foliageColor: Color(0xFF65A30D), rockColor: Color(0xFF78716C), waterColor: Color(0xFF0369A1), weather: 'clear', ambientTempC: 24, waterCount: 3, bushCount: 22, rockCount: 20, preyDensity: 34, predatorCount: 5),
    SerpentEnvSpec(index: 10, id: 'tunnels', nameEn: 'Underground Tunnels', nameAr: 'الأنفاق السفلية', groundA: Color(0xFF1E1B2E), groundB: Color(0xFF0F0D1A), foliageColor: Color(0xFF6366F1), rockColor: Color(0xFF475569), waterColor: Color(0xFF06B6D4), weather: 'fog', ambientTempC: 16, waterCount: 4, bushCount: 12, rockCount: 32, preyDensity: 24, predatorCount: 7),
    SerpentEnvSpec(index: 11, id: 'snow', nameEn: 'Frozen Tundra', nameAr: 'التندرا الثلجية', groundA: Color(0xFF64748B), groundB: Color(0xFF475569), foliageColor: Color(0xFF0F766E), rockColor: Color(0xFF94A3B8), waterColor: Color(0xFF0284C7), weather: 'snow', ambientTempC: -8, waterCount: 4, bushCount: 14, rockCount: 22, preyDensity: 22, predatorCount: 6),
    SerpentEnvSpec(index: 12, id: 'volcanic', nameEn: 'Volcanic Caldera', nameAr: 'المنطقة البركانية', groundA: Color(0xFF2B1312), groundB: Color(0xFF180808), foliageColor: Color(0xFFB45309), rockColor: Color(0xFF57534E), waterColor: Color(0xFFEA580C), weather: 'ash', ambientTempC: 52, waterCount: 4, bushCount: 8, rockCount: 28, preyDensity: 22, predatorCount: 7),
    SerpentEnvSpec(index: 13, id: 'ruins', nameEn: 'Ancient Ruins', nameAr: 'الآثار القديمة', groundA: Color(0xFF3A3021), groundB: Color(0xFF231C12), foliageColor: Color(0xFF15803D), rockColor: Color(0xFFA8A29E), waterColor: Color(0xFF0EA5E9), weather: 'dust', ambientTempC: 28, waterCount: 4, bushCount: 20, rockCount: 26, preyDensity: 26, predatorCount: 7),
    SerpentEnvSpec(index: 14, id: 'prehistoric', nameEn: 'Prehistoric Wilderness', nameAr: 'براري ما قبل التاريخ', groundA: Color(0xFF1F3823), groundB: Color(0xFF112115), foliageColor: Color(0xFF059669), rockColor: Color(0xFF78716C), waterColor: Color(0xFF0891B2), weather: 'rain', ambientTempC: 34, waterCount: 6, bushCount: 30, rockCount: 22, preyDensity: 32, predatorCount: 8),
  ];

  static SerpentEnvSpec resolve(int index) =>
      catalog[index.clamp(0, catalog.length - 1)];

  static SerpentEnvSpec resolveById(String id) {
    for (final e in catalog) {
      if (e.id == id) return e;
    }
    return catalog.first;
  }
}

/// 12 Ecosystem Prey Species with unique nutritional & behavioral properties.
class PreySpec {
  const PreySpec({
    required this.id,
    required this.nameEn,
    required this.color,
    required this.accent,
    required this.radius,
    required this.speed,
    required this.nutrition,
    required this.growth,
    required this.xp,
    required this.aquatic,
  });

  final int id;
  final String nameEn;
  final Color color;
  final Color accent;
  final double radius;
  final double speed;
  final double nutrition;
  final double growth;
  final int xp;
  final bool aquatic;

  static const List<PreySpec> catalog = [
    PreySpec(id: 0, nameEn: 'Beetle', color: Color(0xFF4ADE80), accent: Color(0xFF166534), radius: 5.5, speed: 32, nutrition: 10, growth: 6, xp: 10, aquatic: false),
    PreySpec(id: 1, nameEn: 'Earthworm', color: Color(0xFFFDA4AF), accent: Color(0xFFBE123C), radius: 5.0, speed: 20, nutrition: 12, growth: 7, xp: 10, aquatic: false),
    PreySpec(id: 2, nameEn: 'Tree Frog', color: Color(0xFF22C55E), accent: Color(0xFFFACC15), radius: 7.5, speed: 68, nutrition: 18, growth: 11, xp: 18, aquatic: false),
    PreySpec(id: 3, nameEn: 'Field Mouse', color: Color(0xFFD6D3D1), accent: Color(0xFFF472B6), radius: 7.5, speed: 78, nutrition: 20, growth: 13, xp: 20, aquatic: false),
    PreySpec(id: 4, nameEn: 'Wild Rat', color: Color(0xFF78716C), accent: Color(0xFFA8A29E), radius: 9.0, speed: 86, nutrition: 26, growth: 16, xp: 26, aquatic: false),
    PreySpec(id: 5, nameEn: 'Songbird', color: Color(0xFF38BDF8), accent: Color(0xFFFACC15), radius: 8.0, speed: 112, nutrition: 28, growth: 17, xp: 32, aquatic: false),
    PreySpec(id: 6, nameEn: 'Wild Egg', color: Color(0xFFFEF3C7), accent: Color(0xFFD97706), radius: 7.0, speed: 0, nutrition: 24, growth: 15, xp: 22, aquatic: false),
    PreySpec(id: 7, nameEn: 'River Fish', color: Color(0xFF60A5FA), accent: Color(0xFFBAE6FD), radius: 8.0, speed: 82, nutrition: 24, growth: 15, xp: 25, aquatic: true),
    PreySpec(id: 8, nameEn: 'Desert Lizard', color: Color(0xFFF59E0B), accent: Color(0xFF92400E), radius: 8.5, speed: 98, nutrition: 28, growth: 18, xp: 30, aquatic: false),
    PreySpec(id: 9, nameEn: 'Wild Rabbit', color: Color(0xFFE7E5E4), accent: Color(0xFFA8A29E), radius: 10.5, speed: 118, nutrition: 38, growth: 24, xp: 40, aquatic: false),
    PreySpec(id: 10, nameEn: 'Golden Serpent Meat', color: Color(0xFFFB923C), accent: Color(0xFFFEF08A), radius: 10.0, speed: 0, nutrition: 48, growth: 30, xp: 55, aquatic: false),
    PreySpec(id: 11, nameEn: 'Spirit Wisp', color: Color(0xFF00F5FF), accent: Color(0xFFE879F9), radius: 9.5, speed: 105, nutrition: 60, growth: 38, xp: 90, aquatic: false),
  ];
}

/// 8 Wildlife Predator Archetypes with distinct AI hunting behaviors.
class PredatorKind {
  static const int eagle = 0;
  static const int owl = 1;
  static const int mongoose = 2;
  static const int crocodile = 3;
  static const int wildCat = 4;
  static const int monitor = 5;
  static const int apexBoss = 6;

  static const List<String> namesEn = [
    'Golden Eagle',
    'Night Owl',
    'Hunter Mongoose',
    'River Crocodile',
    'Shadow Panther',
    'Giant Monitor',
    'Apex Titan Predator',
  ];
}

/// 200 Original Campaign Missions across 15 environments & 12 varied objective types.
class SerpentMissionConfig {
  const SerpentMissionConfig({
    required this.missionId,
    required this.mode,
    required this.env,
    required this.objectiveType,
    required this.objectiveTarget,
    required this.timeLimitSec,
    required this.seed,
    required this.titleEn,
    required this.titleAr,
    required this.rewardCoins,
    required this.rewardEvo,
    required this.rewardGems,
    required this.rewardDna,
  });

  final int missionId;
  final String mode; // classic, survival, campaign, endless, arena, time_attack, hunting, predator_survival, boss, daily, procedural, custom
  final SerpentEnvSpec env;
  final String objectiveType; // reach_length, eat_prey, survive_time, escape_predator, discover_shrine, collect_rare, defeat_rivals, cross_hazard, protect_eggs, stealth_hunt, obstacle_course, defeat_boss
  final int objectiveTarget;
  final double timeLimitSec;
  final int seed;
  final String titleEn;
  final String titleAr;
  final int rewardCoins;
  final int rewardEvo;
  final int rewardGems;
  final int rewardDna;

  static const List<String> objectiveTypes = [
    'reach_length',
    'eat_prey',
    'survive_time',
    'escape_predator',
    'discover_shrine',
    'collect_rare',
    'defeat_rivals',
    'cross_hazard',
    'protect_eggs',
    'stealth_hunt',
    'obstacle_course',
    'defeat_boss',
  ];

  static SerpentMissionConfig resolve({
    required String mode,
    required int missionId,
    int envOverride = -1,
    int seed = 20261229,
  }) {
    final mId = missionId.clamp(1, 200);
    final envIdx = envOverride >= 0
        ? envOverride.clamp(0, 14)
        : (((mId - 1) * 15) ~/ 200).clamp(0, 14);
    final env = SerpentEnvSpec.resolve(envIdx);
    final rng = math.Random(seed ^ (mId * 6131));

    if (mode == 'boss') {
      return SerpentMissionConfig(
        missionId: mId,
        mode: mode,
        env: env,
        objectiveType: 'defeat_boss',
        objectiveTarget: 1,
        timeLimitSec: 0,
        seed: seed ^ mId,
        titleEn: 'Apex Predator Boss #${(mId - 1) % 15 + 1}',
        titleAr: 'زعيم المفترسين #${(mId - 1) % 15 + 1}',
        rewardCoins: 420 + mId * 12,
        rewardEvo: 18 + (mId ~/ 8),
        rewardGems: 10 + (mId ~/ 12),
        rewardDna: 12,
      );
    }
    if (mode == 'arena') {
      return SerpentMissionConfig(
        missionId: mId,
        mode: mode,
        env: env,
        objectiveType: 'defeat_rivals',
        objectiveTarget: 3 + (mId % 4),
        timeLimitSec: 0,
        seed: seed ^ (mId * 41),
        titleEn: 'Serpent Arena Royale',
        titleAr: 'حلبة معركة الأفاعي',
        rewardCoins: 360 + mId * 10,
        rewardEvo: 15,
        rewardGems: 8,
        rewardDna: 10,
      );
    }
    if (mode == 'time_attack') {
      return SerpentMissionConfig(
        missionId: mId,
        mode: mode,
        env: env,
        objectiveType: 'eat_prey',
        objectiveTarget: 14 + (mId % 10),
        timeLimitSec: 75.0,
        seed: seed ^ (mId * 71),
        titleEn: 'Frenzy Time Attack',
        titleAr: 'سباق الصيد الزمني',
        rewardCoins: 320,
        rewardEvo: 14,
        rewardGems: 7,
        rewardDna: 8,
      );
    }
    if (mode == 'hunting') {
      return SerpentMissionConfig(
        missionId: mId,
        mode: mode,
        env: env,
        objectiveType: 'stealth_hunt',
        objectiveTarget: 8 + (mId % 6),
        timeLimitSec: 0,
        seed: seed ^ (mId * 89),
        titleEn: 'Apex Stalker Hunt',
        titleAr: 'تحدي الصيد الخفي',
        rewardCoins: 340,
        rewardEvo: 16,
        rewardGems: 8,
        rewardDna: 9,
      );
    }
    if (mode == 'predator_survival') {
      return SerpentMissionConfig(
        missionId: mId,
        mode: mode,
        env: env,
        objectiveType: 'survive_time',
        objectiveTarget: 60,
        timeLimitSec: 0,
        seed: seed ^ (mId * 97),
        titleEn: 'Predator Territory Survival',
        titleAr: 'البقاء بين المفترسين',
        rewardCoins: 380,
        rewardEvo: 18,
        rewardGems: 9,
        rewardDna: 10,
      );
    }
    if (mode == 'classic' || mode == 'endless' || mode == 'survival') {
      return SerpentMissionConfig(
        missionId: mId,
        mode: mode,
        env: env,
        objectiveType: 'reach_length',
        objectiveTarget: mode == 'classic' ? 280 : 9999,
        timeLimitSec: 0,
        seed: seed ^ (mId * 13),
        titleEn: mode == 'classic'
            ? 'Classic Growth Arena'
            : (mode == 'endless' ? 'Endless Titan Growth' : 'Open-World Survival'),
        titleAr: mode == 'classic'
            ? 'الوضع الكلاسيكي'
            : (mode == 'endless' ? 'النمو اللانهائي' : 'البقاء في العالم المفتوح'),
        rewardCoins: 240,
        rewardEvo: 12,
        rewardGems: 6,
        rewardDna: 6,
      );
    }

    // 200 Campaign + Daily + Procedural Missions with rotating 12 objective types!
    final objType = (mId % 15 == 0)
        ? 'defeat_boss'
        : objectiveTypes[(mId - 1 + rng.nextInt(2)) % (objectiveTypes.length - 1)];

    int target = 10;
    String en = 'Wilderness Hunt';
    String ar = 'مهمة البرية';
    switch (objType) {
      case 'reach_length':
        target = 160 + (mId * 2).clamp(0, 320);
        en = 'Grow to ${target}cm';
        ar = 'انمُ حتى طول $target سم';
        break;
      case 'eat_prey':
        target = 8 + (mId ~/ 12).clamp(0, 18);
        en = 'Consume $target Wild Prey';
        ar = 'اصطد $target فرائس برية';
        break;
      case 'survive_time':
        target = 35 + (mId ~/ 8).clamp(0, 45);
        en = 'Survive ${target}s in ${env.nameEn}';
        ar = 'ابقَ حياً $target ثانية';
        break;
      case 'escape_predator':
        target = 3 + (mId ~/ 40).clamp(0, 4);
        en = 'Evade $target Predator Pursuits';
        ar = 'اهرب من $target مطاردات مفترسة';
        break;
      case 'discover_shrine':
        target = 2 + (mId ~/ 50).clamp(0, 3);
        en = 'Discover $target Hidden Landmarks';
        ar = 'اكتشف $target معالم مخفية';
        break;
      case 'collect_rare':
        target = 3 + (mId ~/ 30).clamp(0, 6);
        en = 'Collect $target Rare DNA Crystals';
        ar = 'اجمع $target بلورات DNA نادرة';
        break;
      case 'defeat_rivals':
        target = 2 + (mId ~/ 45).clamp(0, 5);
        en = 'Defeat $target Rival Snakes';
        ar = 'اهزم $target أفاعٍ منافسة';
        break;
      case 'cross_hazard':
        target = 3 + (mId ~/ 40).clamp(0, 4);
        en = 'Traverse $target Hazard Zones';
        ar = 'اعبر $target مناطق خطرة';
        break;
      case 'protect_eggs':
        target = 30 + (mId ~/ 10).clamp(0, 30);
        en = 'Protect Nest Eggs (${target}s)';
        ar = 'احمِ عش البيض ($target ث)';
        break;
      case 'stealth_hunt':
        target = 4 + (mId ~/ 30).clamp(0, 8);
        en = 'Ambush $target Prey from Stealth';
        ar = 'اصطد $target فرائس بالكمين الخفي';
        break;
      case 'obstacle_course':
        target = 4 + (mId ~/ 35).clamp(0, 5);
        en = 'Weave Through $target Waypoints';
        ar = 'تجاوز $target بوابات العوائق';
        break;
      default:
        target = 1;
        en = 'Defeat Apex Guardian Boss';
        ar = 'اهزم الزعيم الحارس العملاق';
        break;
    }

    return SerpentMissionConfig(
      missionId: mId,
      mode: mode,
      env: env,
      objectiveType: objType,
      objectiveTarget: target,
      timeLimitSec: objType == 'obstacle_course' ? 65.0 : 0.0,
      seed: seed ^ (mId * 4999),
      titleEn: en,
      titleAr: ar,
      rewardCoins: 120 + mId * 9,
      rewardEvo: 8 + (mId ~/ 10),
      rewardGems: 4 + (mId ~/ 18),
      rewardDna: 4 + (mId ~/ 25),
    );
  }
}
