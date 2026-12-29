import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Spacecraft class categories across 20 playable hulls.
class ShipClass {
  static const String lightFighter = 'light_fighter';
  static const String heavyFighter = 'heavy_fighter';
  static const String interceptor = 'interceptor';
  static const String bomber = 'bomber';
  static const String stealth = 'stealth';
  static const String battleCruiser = 'battle_cruiser';
  static const String experimental = 'experimental';
  static const String legendary = 'legendary';
}

/// Data-driven configuration for each of the 20 original playable spacecraft.
class SpacecraftSpec {
  const SpacecraftSpec({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.shipClass,
    required this.hullStyle,
    required this.hullPrimary,
    required this.hullSecondary,
    required this.canopyColor,
    required this.thrusterColor,
    required this.maxHealth,
    required this.armor,
    required this.maxShield,
    required this.moveSpeed,
    required this.maneuverability,
    required this.damageMult,
    required this.fireRateMult,
    required this.critChance,
    required this.maxEnergy,
    required this.specialId,
    required this.upgradeCap,
    required this.defaultWeaponId,
    required this.secondaryWeaponId,
    required this.wingSpan,
    required this.thrusterCount,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String shipClass;
  final int hullStyle; // 0..7 distinct silhouette families
  final Color hullPrimary;
  final Color hullSecondary;
  final Color canopyColor;
  final Color thrusterColor;
  final double maxHealth;
  final double armor;
  final double maxShield;
  final double moveSpeed;
  final double maneuverability;
  final double damageMult;
  final double fireRateMult;
  final double critChance;
  final double maxEnergy;
  final String specialId;
  final int upgradeCap;
  final String defaultWeaponId;
  final String secondaryWeaponId;
  final double wingSpan;
  final int thrusterCount;

  static const List<SpacecraftSpec> catalog = [
    // 1–3: Light Fighters
    SpacecraftSpec(
      id: 'vanguard_mk1',
      nameEn: 'Vanguard Mk-I',
      nameAr: 'فانغارد Mk-I',
      shipClass: ShipClass.lightFighter,
      hullStyle: 0,
      hullPrimary: Color(0xFFCBD5E1),
      hullSecondary: Color(0xFF2563EB),
      canopyColor: Color(0xFFF59E0B),
      thrusterColor: Color(0xFF38BDF8),
      maxHealth: 110,
      armor: 14,
      maxShield: 75,
      moveSpeed: 390,
      maneuverability: 0.92,
      damageMult: 1.0,
      fireRateMult: 1.05,
      critChance: 0.12,
      maxEnergy: 100,
      specialId: 'overdrive_barrage',
      upgradeCap: 10,
      defaultWeaponId: 'plasma_twin',
      secondaryWeaponId: 'seeker_micro',
      wingSpan: 24,
      thrusterCount: 2,
    ),
    SpacecraftSpec(
      id: 'sparrow_dart',
      nameEn: 'Sparrow X-7',
      nameAr: 'سبارو X-7',
      shipClass: ShipClass.lightFighter,
      hullStyle: 0,
      hullPrimary: Color(0xFFE2E8F0),
      hullSecondary: Color(0xFF0EA5E9),
      canopyColor: Color(0xFF22D3EE),
      thrusterColor: Color(0xFF06B6D4),
      maxHealth: 100,
      armor: 12,
      maxShield: 85,
      moveSpeed: 420,
      maneuverability: 0.96,
      damageMult: 0.98,
      fireRateMult: 1.15,
      critChance: 0.15,
      maxEnergy: 110,
      specialId: 'emp_pulse',
      upgradeCap: 10,
      defaultWeaponId: 'vulcan_gatling',
      secondaryWeaponId: 'ion_lance',
      wingSpan: 22,
      thrusterCount: 2,
    ),
    SpacecraftSpec(
      id: 'kestrel_wing',
      nameEn: 'Kestrel Wing',
      nameAr: 'جناح كيستريل',
      shipClass: ShipClass.lightFighter,
      hullStyle: 0,
      hullPrimary: Color(0xFF94A3B8),
      hullSecondary: Color(0xFF10B981),
      canopyColor: Color(0xFFFDE047),
      thrusterColor: Color(0xFF34D399),
      maxHealth: 120,
      armor: 16,
      maxShield: 90,
      moveSpeed: 405,
      maneuverability: 0.94,
      damageMult: 1.06,
      fireRateMult: 1.12,
      critChance: 0.16,
      maxEnergy: 115,
      specialId: 'drone_swarm',
      upgradeCap: 10,
      defaultWeaponId: 'plasma_tri',
      secondaryWeaponId: 'drone_wingman',
      wingSpan: 25,
      thrusterCount: 2,
    ),
    // 4–6: Interceptors
    SpacecraftSpec(
      id: 'falcon_needle',
      nameEn: 'Falcon Needle',
      nameAr: 'إبرة الصقر',
      shipClass: ShipClass.interceptor,
      hullStyle: 1,
      hullPrimary: Color(0xFF64748B),
      hullSecondary: Color(0xFF38BDF8),
      canopyColor: Color(0xFFFACC15),
      thrusterColor: Color(0xFF60A5FA),
      maxHealth: 105,
      armor: 15,
      maxShield: 95,
      moveSpeed: 465,
      maneuverability: 1.0,
      damageMult: 1.10,
      fireRateMult: 1.24,
      critChance: 0.22,
      maxEnergy: 120,
      specialId: 'phase_overclock',
      upgradeCap: 12,
      defaultWeaponId: 'rail_needle',
      secondaryWeaponId: 'seeker_micro',
      wingSpan: 21,
      thrusterCount: 2,
    ),
    SpacecraftSpec(
      id: 'zephyr_blade',
      nameEn: 'Zephyr Blade',
      nameAr: 'نصل زيفير',
      shipClass: ShipClass.interceptor,
      hullStyle: 1,
      hullPrimary: Color(0xFFE2E8F0),
      hullSecondary: Color(0xFF6366F1),
      canopyColor: Color(0xFF38BDF8),
      thrusterColor: Color(0xFF818CF8),
      maxHealth: 115,
      armor: 17,
      maxShield: 105,
      moveSpeed: 475,
      maneuverability: 1.0,
      damageMult: 1.14,
      fireRateMult: 1.28,
      critChance: 0.24,
      maxEnergy: 125,
      specialId: 'chrono_dilate',
      upgradeCap: 12,
      defaultWeaponId: 'laser_prism',
      secondaryWeaponId: 'arc_tether',
      wingSpan: 23,
      thrusterCount: 3,
    ),
    SpacecraftSpec(
      id: 'tempest_vector',
      nameEn: 'Tempest Vector',
      nameAr: 'فيكتور العاصفة',
      shipClass: ShipClass.interceptor,
      hullStyle: 1,
      hullPrimary: Color(0xFF94A3B8),
      hullSecondary: Color(0xFFEC4899),
      canopyColor: Color(0xFFFDE047),
      thrusterColor: Color(0xFFF472B6),
      maxHealth: 125,
      armor: 18,
      maxShield: 110,
      moveSpeed: 485,
      maneuverability: 1.0,
      damageMult: 1.18,
      fireRateMult: 1.32,
      critChance: 0.26,
      maxEnergy: 130,
      specialId: 'overdrive_barrage',
      upgradeCap: 12,
      defaultWeaponId: 'pulse_scatter',
      secondaryWeaponId: 'homing_swarm',
      wingSpan: 24,
      thrusterCount: 3,
    ),
    // 7–9: Heavy Fighters
    SpacecraftSpec(
      id: 'bastion_iron',
      nameEn: 'Iron Bastion',
      nameAr: 'الحصن الحديدي',
      shipClass: ShipClass.heavyFighter,
      hullStyle: 2,
      hullPrimary: Color(0xFF94A3B8),
      hullSecondary: Color(0xFFF59E0B),
      canopyColor: Color(0xFF38BDF8),
      thrusterColor: Color(0xFFF97316),
      maxHealth: 180,
      armor: 34,
      maxShield: 130,
      moveSpeed: 340,
      maneuverability: 0.80,
      damageMult: 1.26,
      fireRateMult: 1.04,
      critChance: 0.16,
      maxEnergy: 130,
      specialId: 'aegis_dome',
      upgradeCap: 12,
      defaultWeaponId: 'heavy_autocannon',
      secondaryWeaponId: 'guided_torpedo',
      wingSpan: 28,
      thrusterCount: 3,
    ),
    SpacecraftSpec(
      id: 'paladin_valkyrie',
      nameEn: 'Valkyrie MK-IV',
      nameAr: 'فالكيري MK-IV',
      shipClass: ShipClass.heavyFighter,
      hullStyle: 2,
      hullPrimary: Color(0xFFCBD5E1),
      hullSecondary: Color(0xFFEF4444),
      canopyColor: Color(0xFFFACC15),
      thrusterColor: Color(0xFFFB923C),
      maxHealth: 195,
      armor: 38,
      maxShield: 140,
      moveSpeed: 350,
      maneuverability: 0.82,
      damageMult: 1.32,
      fireRateMult: 1.08,
      critChance: 0.18,
      maxEnergy: 135,
      specialId: 'orbital_hammer',
      upgradeCap: 14,
      defaultWeaponId: 'plasma_heavy',
      secondaryWeaponId: 'flak_burst',
      wingSpan: 29,
      thrusterCount: 3,
    ),
    SpacecraftSpec(
      id: 'crusader_rex',
      nameEn: 'Crusader Rex',
      nameAr: 'كروسيدر ريكس',
      shipClass: ShipClass.heavyFighter,
      hullStyle: 2,
      hullPrimary: Color(0xFF64748B),
      hullSecondary: Color(0xFF14B8A6),
      canopyColor: Color(0xFF67E8F9),
      thrusterColor: Color(0xFF2DD4BF),
      maxHealth: 210,
      armor: 42,
      maxShield: 155,
      moveSpeed: 345,
      maneuverability: 0.81,
      damageMult: 1.36,
      fireRateMult: 1.12,
      critChance: 0.20,
      maxEnergy: 140,
      specialId: 'aegis_dome',
      upgradeCap: 14,
      defaultWeaponId: 'ion_storm',
      secondaryWeaponId: 'turret_pointdef',
      wingSpan: 30,
      thrusterCount: 4,
    ),
    // 10–11: Bombers
    SpacecraftSpec(
      id: 'thunder_anvil',
      nameEn: 'Thunder Anvil',
      nameAr: 'سندان الرعد',
      shipClass: ShipClass.bomber,
      hullStyle: 3,
      hullPrimary: Color(0xFF78716C),
      hullSecondary: Color(0xFFF97316),
      canopyColor: Color(0xFFFEF08A),
      thrusterColor: Color(0xFFEF4444),
      maxHealth: 225,
      armor: 45,
      maxShield: 125,
      moveSpeed: 315,
      maneuverability: 0.75,
      damageMult: 1.48,
      fireRateMult: 0.96,
      critChance: 0.20,
      maxEnergy: 145,
      specialId: 'orbital_hammer',
      upgradeCap: 14,
      defaultWeaponId: 'nova_mortar',
      secondaryWeaponId: 'guided_torpedo',
      wingSpan: 32,
      thrusterCount: 4,
    ),
    SpacecraftSpec(
      id: 'cataclysm_b9',
      nameEn: 'Cataclysm B-9',
      nameAr: 'كاتاكليزم B-9',
      shipClass: ShipClass.bomber,
      hullStyle: 3,
      hullPrimary: Color(0xFF57534E),
      hullSecondary: Color(0xFFDC2626),
      canopyColor: Color(0xFFF97316),
      thrusterColor: Color(0xFFFACC15),
      maxHealth: 240,
      armor: 48,
      maxShield: 145,
      moveSpeed: 320,
      maneuverability: 0.77,
      damageMult: 1.56,
      fireRateMult: 1.0,
      critChance: 0.22,
      maxEnergy: 155,
      specialId: 'nova_detonation',
      upgradeCap: 14,
      defaultWeaponId: 'cluster_bomb',
      secondaryWeaponId: 'orbital_lance',
      wingSpan: 33,
      thrusterCount: 4,
    ),
    // 12–13: Stealth Ships
    SpacecraftSpec(
      id: 'wraith_shadow',
      nameEn: 'Wraith Shadow',
      nameAr: 'شبح الظل',
      shipClass: ShipClass.stealth,
      hullStyle: 4,
      hullPrimary: Color(0xFF334155),
      hullSecondary: Color(0xFF8B5CF6),
      canopyColor: Color(0xFFC084FC),
      thrusterColor: Color(0xFFA855F7),
      maxHealth: 135,
      armor: 22,
      maxShield: 150,
      moveSpeed: 455,
      maneuverability: 0.98,
      damageMult: 1.38,
      fireRateMult: 1.22,
      critChance: 0.34,
      maxEnergy: 150,
      specialId: 'stealth_cloak',
      upgradeCap: 14,
      defaultWeaponId: 'gauss_sniper',
      secondaryWeaponId: 'emp_disruptor',
      wingSpan: 27,
      thrusterCount: 2,
    ),
    SpacecraftSpec(
      id: 'spectre_eclipse',
      nameEn: 'Spectre Eclipse',
      nameAr: 'طيف الكسوف',
      shipClass: ShipClass.stealth,
      hullStyle: 4,
      hullPrimary: Color(0xFF1E293B),
      hullSecondary: Color(0xFF22D3EE),
      canopyColor: Color(0xFF38BDF8),
      thrusterColor: Color(0xFF06B6D4),
      maxHealth: 145,
      armor: 25,
      maxShield: 165,
      moveSpeed: 465,
      maneuverability: 1.0,
      damageMult: 1.44,
      fireRateMult: 1.26,
      critChance: 0.38,
      maxEnergy: 160,
      specialId: 'stealth_cloak',
      upgradeCap: 15,
      defaultWeaponId: 'laser_cutter',
      secondaryWeaponId: 'arc_coil',
      wingSpan: 28,
      thrusterCount: 2,
    ),
    // 14–15: Battle Cruisers
    SpacecraftSpec(
      id: 'sovereign_dread',
      nameEn: 'Sovereign Cruiser',
      nameAr: 'طراد السيادة',
      shipClass: ShipClass.battleCruiser,
      hullStyle: 5,
      hullPrimary: Color(0xFFCBD5E1),
      hullSecondary: Color(0xFF0284C7),
      canopyColor: Color(0xFF38BDF8),
      thrusterColor: Color(0xFF0EA5E9),
      maxHealth: 310,
      armor: 58,
      maxShield: 220,
      moveSpeed: 295,
      maneuverability: 0.72,
      damageMult: 1.62,
      fireRateMult: 1.15,
      critChance: 0.22,
      maxEnergy: 175,
      specialId: 'orbital_hammer',
      upgradeCap: 16,
      defaultWeaponId: 'plasma_heavy',
      secondaryWeaponId: 'turret_sentinel',
      wingSpan: 34,
      thrusterCount: 4,
    ),
    SpacecraftSpec(
      id: 'titan_aegis',
      nameEn: 'Titan Aegis',
      nameAr: 'تايتان إيجيس',
      shipClass: ShipClass.battleCruiser,
      hullStyle: 5,
      hullPrimary: Color(0xFF94A3B8),
      hullSecondary: Color(0xFFEAB308),
      canopyColor: Color(0xFFFEF08A),
      thrusterColor: Color(0xFFF59E0B),
      maxHealth: 350,
      armor: 65,
      maxShield: 260,
      moveSpeed: 290,
      maneuverability: 0.70,
      damageMult: 1.68,
      fireRateMult: 1.18,
      critChance: 0.24,
      maxEnergy: 185,
      specialId: 'aegis_dome',
      upgradeCap: 16,
      defaultWeaponId: 'rail_hyper',
      secondaryWeaponId: 'orbital_lance',
      wingSpan: 36,
      thrusterCount: 4,
    ),
    // 16–18: Experimental Spacecraft
    SpacecraftSpec(
      id: 'chronos_lab',
      nameEn: 'Chronos X-0',
      nameAr: 'كرونوس X-0',
      shipClass: ShipClass.experimental,
      hullStyle: 6,
      hullPrimary: Color(0xFFE2E8F0),
      hullSecondary: Color(0xFF06B6D4),
      canopyColor: Color(0xFF67E8F9),
      thrusterColor: Color(0xFF22D3EE),
      maxHealth: 230,
      armor: 42,
      maxShield: 240,
      moveSpeed: 430,
      maneuverability: 0.96,
      damageMult: 1.72,
      fireRateMult: 1.30,
      critChance: 0.30,
      maxEnergy: 200,
      specialId: 'chrono_dilate',
      upgradeCap: 18,
      defaultWeaponId: 'gravity_singularity',
      secondaryWeaponId: 'arc_coil',
      wingSpan: 30,
      thrusterCount: 3,
    ),
    SpacecraftSpec(
      id: 'tesla_arc',
      nameEn: 'Volt Archon',
      nameAr: 'أركون البرق',
      shipClass: ShipClass.experimental,
      hullStyle: 6,
      hullPrimary: Color(0xFF475569),
      hullSecondary: Color(0xFF38BDF8),
      canopyColor: Color(0xFF93C5FD),
      thrusterColor: Color(0xFF60A5FA),
      maxHealth: 245,
      armor: 46,
      maxShield: 265,
      moveSpeed: 420,
      maneuverability: 0.94,
      damageMult: 1.78,
      fireRateMult: 1.32,
      critChance: 0.32,
      maxEnergy: 210,
      specialId: 'emp_pulse',
      upgradeCap: 18,
      defaultWeaponId: 'arc_coil',
      secondaryWeaponId: 'ion_storm',
      wingSpan: 31,
      thrusterCount: 3,
    ),
    SpacecraftSpec(
      id: 'singularity_mk9',
      nameEn: 'Singularity Mk-IX',
      nameAr: 'سينغولاريتي Mk-IX',
      shipClass: ShipClass.experimental,
      hullStyle: 6,
      hullPrimary: Color(0xFF312E81),
      hullSecondary: Color(0xFFC084FC),
      canopyColor: Color(0xFFF5D0FE),
      thrusterColor: Color(0xFFA855F7),
      maxHealth: 260,
      armor: 50,
      maxShield: 280,
      moveSpeed: 425,
      maneuverability: 0.95,
      damageMult: 1.85,
      fireRateMult: 1.35,
      critChance: 0.34,
      maxEnergy: 220,
      specialId: 'gravity_collapse',
      upgradeCap: 18,
      defaultWeaponId: 'gravity_vortex',
      secondaryWeaponId: 'drone_swarm_pod',
      wingSpan: 31,
      thrusterCount: 3,
    ),
    // 19–20: Legendary Spacecraft
    SpacecraftSpec(
      id: 'solaris_seraph',
      nameEn: 'Solaris Seraph',
      nameAr: 'سيراف سولاريس',
      shipClass: ShipClass.legendary,
      hullStyle: 7,
      hullPrimary: Color(0xFFFEF3C7),
      hullSecondary: Color(0xFFF59E0B),
      canopyColor: Color(0xFF38BDF8),
      thrusterColor: Color(0xFFFACC15),
      maxHealth: 360,
      armor: 68,
      maxShield: 340,
      moveSpeed: 455,
      maneuverability: 0.98,
      damageMult: 2.05,
      fireRateMult: 1.42,
      critChance: 0.38,
      maxEnergy: 240,
      specialId: 'nova_detonation',
      upgradeCap: 20,
      defaultWeaponId: 'solar_beam',
      secondaryWeaponId: 'homing_swarm',
      wingSpan: 34,
      thrusterCount: 4,
    ),
    SpacecraftSpec(
      id: 'quds_hyperion',
      nameEn: 'Quds Hyperion Apex',
      nameAr: 'هايبريون قدس الأسطوري',
      shipClass: ShipClass.legendary,
      hullStyle: 7,
      hullPrimary: Color(0xFFF8FAFC),
      hullSecondary: Color(0xFF06B6D4),
      canopyColor: Color(0xFFFACC15),
      thrusterColor: Color(0xFF00F5FF),
      maxHealth: 420,
      armor: 76,
      maxShield: 400,
      moveSpeed: 470,
      maneuverability: 1.0,
      damageMult: 2.25,
      fireRateMult: 1.48,
      critChance: 0.42,
      maxEnergy: 260,
      specialId: 'hyperion_apocalypse',
      upgradeCap: 20,
      defaultWeaponId: 'omega_rail_beam',
      secondaryWeaponId: 'orbital_hammer_pod',
      wingSpan: 36,
      thrusterCount: 4,
    ),
  ];

  static SpacecraftSpec resolve(String id) {
    for (final s in catalog) {
      if (s.id == id) return s;
    }
    return catalog.first;
  }
}

/// 15 weapon archetypes across 25 original weapons.
class WeaponArchetype {
  static const String plasma = 'plasma';
  static const String laser = 'laser';
  static const String rapid = 'rapid';
  static const String homingMissile = 'homing_missile';
  static const String guidedRocket = 'guided_rocket';
  static const String ion = 'ion';
  static const String railgun = 'railgun';
  static const String energyPulse = 'energy_pulse';
  static const String chainLightning = 'chain_lightning';
  static const String explosive = 'explosive';
  static const String orbitalStrike = 'orbital_strike';
  static const String emp = 'emp';
  static const String gravity = 'gravity';
  static const String drone = 'drone';
  static const String turret = 'turret';
}

class WeaponSpec {
  const WeaponSpec({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.archetype,
    required this.damageType,
    required this.damage,
    required this.cooldown,
    required this.projectileSpeed,
    required this.burstCount,
    required this.spreadRad,
    required this.pierce,
    required this.blastRadius,
    required this.color,
    this.isSecondary = false,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String archetype;
  final String damageType; // kinetic, plasma, ion, beam, emp, gravity, explosive
  final double damage;
  final double cooldown;
  final double projectileSpeed;
  final int burstCount;
  final double spreadRad;
  final int pierce;
  final double blastRadius;
  final Color color;
  final bool isSecondary;

  static const List<WeaponSpec> catalog = [
    // Plasma Cannons (3)
    WeaponSpec(id: 'plasma_twin', nameEn: 'Twin Plasma Cannon', nameAr: 'مدفع البلازما المزدوج', archetype: WeaponArchetype.plasma, damageType: 'plasma', damage: 16, cooldown: 0.16, projectileSpeed: 740, burstCount: 2, spreadRad: 0.04, pierce: 0, blastRadius: 0, color: Color(0xFF38BDF8)),
    WeaponSpec(id: 'plasma_tri', nameEn: 'Tri-Arc Plasma', nameAr: 'بلازما ثلاثية القوس', archetype: WeaponArchetype.plasma, damageType: 'plasma', damage: 15, cooldown: 0.17, projectileSpeed: 760, burstCount: 3, spreadRad: 0.16, pierce: 0, blastRadius: 0, color: Color(0xFF22D3EE)),
    WeaponSpec(id: 'plasma_heavy', nameEn: 'Solar Plasma Repeater', nameAr: 'مدفع البلازما الشمسي', archetype: WeaponArchetype.plasma, damageType: 'plasma', damage: 28, cooldown: 0.22, projectileSpeed: 690, burstCount: 2, spreadRad: 0.08, pierce: 1, blastRadius: 14, color: Color(0xFFFB923C)),
    // Rapid-Fire Guns (2)
    WeaponSpec(id: 'vulcan_gatling', nameEn: 'Vulcan Rotary Gun', nameAr: 'رشاش فولكان الدوّار', archetype: WeaponArchetype.rapid, damageType: 'kinetic', damage: 10, cooldown: 0.08, projectileSpeed: 860, burstCount: 2, spreadRad: 0.07, pierce: 0, blastRadius: 0, color: Color(0xFFFDE047)),
    WeaponSpec(id: 'heavy_autocannon', nameEn: 'Titan Autocannon', nameAr: 'المدفع الآلي الثقيل', archetype: WeaponArchetype.rapid, damageType: 'kinetic', damage: 19, cooldown: 0.12, projectileSpeed: 820, burstCount: 2, spreadRad: 0.05, pierce: 0, blastRadius: 0, color: Color(0xFFF59E0B)),
    // Laser Beams (3)
    WeaponSpec(id: 'laser_prism', nameEn: 'Prism Laser Beam', nameAr: 'شعاع ليزر المنشور', archetype: WeaponArchetype.laser, damageType: 'beam', damage: 26, cooldown: 0.18, projectileSpeed: 1200, burstCount: 1, spreadRad: 0.0, pierce: 4, blastRadius: 0, color: Color(0xFFEC4899)),
    WeaponSpec(id: 'laser_cutter', nameEn: 'Twin Lance Laser', nameAr: 'ليزر الرمح المزدوج', archetype: WeaponArchetype.laser, damageType: 'beam', damage: 22, cooldown: 0.16, projectileSpeed: 1200, burstCount: 2, spreadRad: 0.02, pierce: 5, blastRadius: 0, color: Color(0xFF06B6D4)),
    WeaponSpec(id: 'solar_beam', nameEn: 'Solar Helios Beam', nameAr: 'شعاع هيليوس الشمسي', archetype: WeaponArchetype.laser, damageType: 'beam', damage: 46, cooldown: 0.24, projectileSpeed: 1200, burstCount: 1, spreadRad: 0.0, pierce: 8, blastRadius: 0, color: Color(0xFFFACC15)),
    // Railguns (3)
    WeaponSpec(id: 'rail_needle', nameEn: 'Needle Railgun', nameAr: 'مدفع السكة الإبري', archetype: WeaponArchetype.railgun, damageType: 'kinetic', damage: 34, cooldown: 0.28, projectileSpeed: 1180, burstCount: 1, spreadRad: 0.0, pierce: 4, blastRadius: 0, color: Color(0xFF93C5FD)),
    WeaponSpec(id: 'gauss_sniper', nameEn: 'Gauss Accelerator', nameAr: 'مسرّع غاوس القناص', archetype: WeaponArchetype.railgun, damageType: 'kinetic', damage: 48, cooldown: 0.34, projectileSpeed: 1260, burstCount: 1, spreadRad: 0.0, pierce: 6, blastRadius: 0, color: Color(0xFFC084FC)),
    WeaponSpec(id: 'rail_hyper', nameEn: 'Hyperion Dual Rail', nameAr: 'سكة هايبريون المزدوجة', archetype: WeaponArchetype.railgun, damageType: 'kinetic', damage: 44, cooldown: 0.28, projectileSpeed: 1260, burstCount: 2, spreadRad: 0.02, pierce: 6, blastRadius: 0, color: Color(0xFF38BDF8)),
    WeaponSpec(id: 'omega_rail_beam', nameEn: 'Omega Star-Piercer', nameAr: 'ثاقب النجوم أوميغا', archetype: WeaponArchetype.railgun, damageType: 'beam', damage: 64, cooldown: 0.24, projectileSpeed: 1320, burstCount: 2, spreadRad: 0.04, pierce: 9, blastRadius: 18, color: Color(0xFF00F5FF)),
    // Energy Pulses (1)
    WeaponSpec(id: 'pulse_scatter', nameEn: 'Wave Energy Pulse', nameAr: 'نبضة الطاقة الموجية', archetype: WeaponArchetype.energyPulse, damageType: 'plasma', damage: 14, cooldown: 0.20, projectileSpeed: 640, burstCount: 5, spreadRad: 0.42, pierce: 1, blastRadius: 0, color: Color(0xFF34D399)),
    // Ion Cannons (2)
    WeaponSpec(id: 'ion_lance', nameEn: 'Ion Shield-Breaker', nameAr: 'مدفع الأيونات محطّم الدروع', archetype: WeaponArchetype.ion, damageType: 'ion', damage: 24, cooldown: 0.22, projectileSpeed: 760, burstCount: 2, spreadRad: 0.06, pierce: 1, blastRadius: 0, color: Color(0xFF60A5FA), isSecondary: true),
    WeaponSpec(id: 'ion_storm', nameEn: 'Ion Storm Cannon', nameAr: 'مدفع عاصفة الأيونات', archetype: WeaponArchetype.ion, damageType: 'ion', damage: 26, cooldown: 0.20, projectileSpeed: 780, burstCount: 3, spreadRad: 0.20, pierce: 1, blastRadius: 16, color: Color(0xFF38BDF8)),
    // Chain Lightning (2)
    WeaponSpec(id: 'arc_tether', nameEn: 'Arc Tether Emitter', nameAr: 'باعث الصواعق المتسلسلة', archetype: WeaponArchetype.chainLightning, damageType: 'ion', damage: 28, cooldown: 0.30, projectileSpeed: 980, burstCount: 1, spreadRad: 0.0, pierce: 3, blastRadius: 0, color: Color(0xFF7DD3FC), isSecondary: true),
    WeaponSpec(id: 'arc_coil', nameEn: 'Tesla Storm Coil', nameAr: 'ملف عاصفة تسلا', archetype: WeaponArchetype.chainLightning, damageType: 'ion', damage: 38, cooldown: 0.28, projectileSpeed: 1020, burstCount: 1, spreadRad: 0.0, pierce: 5, blastRadius: 0, color: Color(0xFF38BDF8)),
    // Homing Missiles & Guided Rockets (3)
    WeaponSpec(id: 'seeker_micro', nameEn: 'Micro Seeker Missiles', nameAr: 'صواريخ البحث الذكية', archetype: WeaponArchetype.homingMissile, damageType: 'explosive', damage: 26, cooldown: 0.65, projectileSpeed: 480, burstCount: 2, spreadRad: 0.45, pierce: 0, blastRadius: 24, color: Color(0xFFF97316), isSecondary: true),
    WeaponSpec(id: 'homing_swarm', nameEn: 'Hydra Swarm Missiles', nameAr: 'سرب صواريخ هيدرا', archetype: WeaponArchetype.homingMissile, damageType: 'explosive', damage: 24, cooldown: 0.72, projectileSpeed: 500, burstCount: 4, spreadRad: 0.75, pierce: 0, blastRadius: 26, color: Color(0xFFFB7185), isSecondary: true),
    WeaponSpec(id: 'guided_torpedo', nameEn: 'Guided Plasma Torpedo', nameAr: 'طوربيد البلازما الموجّه', archetype: WeaponArchetype.guidedRocket, damageType: 'explosive', damage: 56, cooldown: 0.85, projectileSpeed: 440, burstCount: 1, spreadRad: 0.0, pierce: 0, blastRadius: 46, color: Color(0xFFEF4444), isSecondary: true),
    // Explosive Projectiles (3)
    WeaponSpec(id: 'flak_burst', nameEn: 'Flak Shrapnel Cannon', nameAr: 'مدفع الشظايا المتفجرة', archetype: WeaponArchetype.explosive, damageType: 'explosive', damage: 32, cooldown: 0.34, projectileSpeed: 620, burstCount: 2, spreadRad: 0.14, pierce: 0, blastRadius: 34, color: Color(0xFFF59E0B), isSecondary: true),
    WeaponSpec(id: 'nova_mortar', nameEn: 'Nova Shell Mortar', nameAr: 'هاون قذائف نوفا', archetype: WeaponArchetype.explosive, damageType: 'explosive', damage: 54, cooldown: 0.42, projectileSpeed: 540, burstCount: 1, spreadRad: 0.0, pierce: 0, blastRadius: 52, color: Color(0xFFEA580C)),
    WeaponSpec(id: 'cluster_bomb', nameEn: 'Cluster Warhead Pod', nameAr: 'قاذف الرؤوس العنقودية', archetype: WeaponArchetype.explosive, damageType: 'explosive', damage: 36, cooldown: 0.38, projectileSpeed: 560, burstCount: 3, spreadRad: 0.28, pierce: 0, blastRadius: 40, color: Color(0xFFDC2626)),
    // Orbital Strikes (2)
    WeaponSpec(id: 'orbital_lance', nameEn: 'Orbital Strike Beacon', nameAr: 'منارة الضربة المدارية', archetype: WeaponArchetype.orbitalStrike, damageType: 'beam', damage: 92, cooldown: 2.2, projectileSpeed: 1400, burstCount: 1, spreadRad: 0.0, pierce: 10, blastRadius: 54, color: Color(0xFF38BDF8), isSecondary: true),
    WeaponSpec(id: 'orbital_hammer_pod', nameEn: 'Hyperion Orbital Matrix', nameAr: 'مصفوفة القصف المداري', archetype: WeaponArchetype.orbitalStrike, damageType: 'beam', damage: 115, cooldown: 2.0, projectileSpeed: 1400, burstCount: 2, spreadRad: 0.0, pierce: 10, blastRadius: 62, color: Color(0xFF00F5FF), isSecondary: true),
    // EMP Weapons (1)
    WeaponSpec(id: 'emp_disruptor', nameEn: 'EMP Nova Disruptor', nameAr: 'معطّل النبضة الكهرومغناطيسية', archetype: WeaponArchetype.emp, damageType: 'emp', damage: 42, cooldown: 1.5, projectileSpeed: 540, burstCount: 1, spreadRad: 0.0, pierce: 0, blastRadius: 72, color: Color(0xFF818CF8), isSecondary: true),
    // Gravity Weapons (2)
    WeaponSpec(id: 'gravity_singularity', nameEn: 'Gravity Well Cannon', nameAr: 'مدفع بئر الجاذبية', archetype: WeaponArchetype.gravity, damageType: 'gravity', damage: 34, cooldown: 0.45, projectileSpeed: 460, burstCount: 1, spreadRad: 0.0, pierce: 2, blastRadius: 64, color: Color(0xFFA855F7)),
    WeaponSpec(id: 'gravity_vortex', nameEn: 'Dark-Matter Vortex', nameAr: 'دوامة المادة المظلمة', archetype: WeaponArchetype.gravity, damageType: 'gravity', damage: 44, cooldown: 0.48, projectileSpeed: 460, burstCount: 1, spreadRad: 0.0, pierce: 3, blastRadius: 78, color: Color(0xFFD946EF)),
    // Deployable Drones & Defensive Turrets (4)
    WeaponSpec(id: 'drone_wingman', nameEn: 'Wingman Combat Drone', nameAr: 'درون الجناح القتالي', archetype: WeaponArchetype.drone, damageType: 'plasma', damage: 14, cooldown: 0.32, projectileSpeed: 760, burstCount: 1, spreadRad: 0.0, pierce: 0, blastRadius: 0, color: Color(0xFF34D399), isSecondary: true),
    WeaponSpec(id: 'drone_swarm_pod', nameEn: 'Swarm Interceptor Bay', nameAr: 'حظيرة أسراب الدرون', archetype: WeaponArchetype.drone, damageType: 'plasma', damage: 18, cooldown: 0.28, projectileSpeed: 780, burstCount: 2, spreadRad: 0.08, pierce: 0, blastRadius: 0, color: Color(0xFF22D3EE), isSecondary: true),
    WeaponSpec(id: 'turret_pointdef', nameEn: 'Point-Defense Turret', nameAr: 'برج الدفاع الآلي', archetype: WeaponArchetype.turret, damageType: 'kinetic', damage: 16, cooldown: 0.26, projectileSpeed: 840, burstCount: 1, spreadRad: 0.0, pierce: 0, blastRadius: 0, color: Color(0xFF2DD4BF), isSecondary: true),
    WeaponSpec(id: 'turret_sentinel', nameEn: 'Sentinel Rail Turret', nameAr: 'برج سنتينل القتالي', archetype: WeaponArchetype.turret, damageType: 'ion', damage: 24, cooldown: 0.28, projectileSpeed: 920, burstCount: 1, spreadRad: 0.0, pierce: 2, blastRadius: 0, color: Color(0xFF38BDF8), isSecondary: true),
  ];

  static WeaponSpec resolve(String id) {
    for (final w in catalog) {
      if (w.id == id) return w;
    }
    return catalog.first;
  }
}

/// 24 original enemy archetypes spanning all 12 enemy classes.
class EnemyRole {
  static const int scout = 0;
  static const int attackFighter = 1;
  static const int armored = 2;
  static const int kamikaze = 3;
  static const int stealth = 4;
  static const int shieldGen = 5;
  static const int carrier = 6;
  static const int missileLauncher = 7;
  static const int repairShip = 8;
  static const int eliteCommander = 9;
  static const int alienBio = 10;
  static const int battleship = 11;
}

class EnemySpec {
  const EnemySpec({
    required this.id,
    required this.role,
    required this.nameEn,
    required this.hp,
    required this.shield,
    required this.speed,
    required this.radius,
    required this.fireInterval,
    required this.scoreValue,
    required this.hullColor,
    required this.accentColor,
    required this.weakness,
  });

  final int id;
  final int role;
  final String nameEn;
  final double hp;
  final double shield;
  final double speed;
  final double radius;
  final double fireInterval;
  final int scoreValue;
  final Color hullColor;
  final Color accentColor;
  final String weakness;

  static const List<EnemySpec> catalog = [
    EnemySpec(id: 0, role: EnemyRole.scout, nameEn: 'Dart Scout', hp: 26, shield: 0, speed: 122, radius: 13, fireInterval: 2.3, scoreValue: 80, hullColor: Color(0xFF64748B), accentColor: Color(0xFF38BDF8), weakness: 'kinetic'),
    EnemySpec(id: 1, role: EnemyRole.scout, nameEn: 'Needle Recon', hp: 32, shield: 10, speed: 138, radius: 13, fireInterval: 2.0, scoreValue: 95, hullColor: Color(0xFF475569), accentColor: Color(0xFF22D3EE), weakness: 'kinetic'),
    EnemySpec(id: 2, role: EnemyRole.attackFighter, nameEn: 'Viper Striker', hp: 46, shield: 14, speed: 104, radius: 15, fireInterval: 1.75, scoreValue: 130, hullColor: Color(0xFF7F1D1D), accentColor: Color(0xFFEF4444), weakness: 'plasma'),
    EnemySpec(id: 3, role: EnemyRole.attackFighter, nameEn: 'Crimson Raider', hp: 58, shield: 18, speed: 112, radius: 16, fireInterval: 1.55, scoreValue: 155, hullColor: Color(0xFF991B1B), accentColor: Color(0xFFF97316), weakness: 'plasma'),
    EnemySpec(id: 4, role: EnemyRole.armored, nameEn: 'Bulwark Gunship', hp: 125, shield: 20, speed: 68, radius: 19, fireInterval: 1.9, scoreValue: 220, hullColor: Color(0xFF57534E), accentColor: Color(0xFFF59E0B), weakness: 'explosive'),
    EnemySpec(id: 5, role: EnemyRole.armored, nameEn: 'Obsidian Frigate', hp: 160, shield: 35, speed: 62, radius: 21, fireInterval: 1.8, scoreValue: 260, hullColor: Color(0xFF334155), accentColor: Color(0xFFEAB308), weakness: 'beam'),
    EnemySpec(id: 6, role: EnemyRole.kamikaze, nameEn: 'Seeker Drone', hp: 28, shield: 0, speed: 185, radius: 12, fireInterval: 9.0, scoreValue: 110, hullColor: Color(0xFF9A3412), accentColor: Color(0xFFFB923C), weakness: 'kinetic'),
    EnemySpec(id: 7, role: EnemyRole.kamikaze, nameEn: 'Plasma Rammer', hp: 40, shield: 10, speed: 205, radius: 13, fireInterval: 9.0, scoreValue: 135, hullColor: Color(0xFFDC2626), accentColor: Color(0xFFFDE047), weakness: 'emp'),
    EnemySpec(id: 8, role: EnemyRole.stealth, nameEn: 'Phantom Cloak', hp: 52, shield: 30, speed: 118, radius: 15, fireInterval: 1.95, scoreValue: 190, hullColor: Color(0xFF312E81), accentColor: Color(0xFFA855F7), weakness: 'emp'),
    EnemySpec(id: 9, role: EnemyRole.stealth, nameEn: 'Void Stalker', hp: 68, shield: 45, speed: 124, radius: 16, fireInterval: 1.75, scoreValue: 225, hullColor: Color(0xFF1E1B4B), accentColor: Color(0xFFD946EF), weakness: 'emp'),
    EnemySpec(id: 10, role: EnemyRole.shieldGen, nameEn: 'Aegis Projector', hp: 82, shield: 95, speed: 74, radius: 18, fireInterval: 2.6, scoreValue: 240, hullColor: Color(0xFF0F766E), accentColor: Color(0xFF2DD4BF), weakness: 'ion'),
    EnemySpec(id: 11, role: EnemyRole.shieldGen, nameEn: 'Prism Bastion', hp: 105, shield: 130, speed: 68, radius: 19, fireInterval: 2.4, scoreValue: 280, hullColor: Color(0xFF0E7490), accentColor: Color(0xFF38BDF8), weakness: 'ion'),
    EnemySpec(id: 12, role: EnemyRole.carrier, nameEn: 'Hive Drone Carrier', hp: 190, shield: 60, speed: 52, radius: 24, fireInterval: 3.4, scoreValue: 350, hullColor: Color(0xFF3F3F46), accentColor: Color(0xFF10B981), weakness: 'explosive'),
    EnemySpec(id: 13, role: EnemyRole.carrier, nameEn: 'Dread Launch-Bay', hp: 240, shield: 90, speed: 48, radius: 26, fireInterval: 3.1, scoreValue: 410, hullColor: Color(0xFF27272A), accentColor: Color(0xFF34D399), weakness: 'beam'),
    EnemySpec(id: 14, role: EnemyRole.missileLauncher, nameEn: 'Salvo Corvette', hp: 96, shield: 28, speed: 78, radius: 18, fireInterval: 2.35, scoreValue: 230, hullColor: Color(0xFF7C2D12), accentColor: Color(0xFFFB7185), weakness: 'plasma'),
    EnemySpec(id: 15, role: EnemyRole.missileLauncher, nameEn: 'Hellfire Pod', hp: 124, shield: 40, speed: 72, radius: 19, fireInterval: 2.1, scoreValue: 270, hullColor: Color(0xFF881337), accentColor: Color(0xFFF43F5E), weakness: 'ion'),
    EnemySpec(id: 16, role: EnemyRole.repairShip, nameEn: 'Nano-Mend Tender', hp: 78, shield: 55, speed: 82, radius: 16, fireInterval: 3.0, scoreValue: 235, hullColor: Color(0xFF065F46), accentColor: Color(0xFF4ADE80), weakness: 'ion'),
    EnemySpec(id: 17, role: EnemyRole.repairShip, nameEn: 'Bio-Repair Ark', hp: 102, shield: 70, speed: 78, radius: 17, fireInterval: 2.8, scoreValue: 275, hullColor: Color(0xFF14532D), accentColor: Color(0xFF86EFAC), weakness: 'plasma'),
    EnemySpec(id: 18, role: EnemyRole.eliteCommander, nameEn: 'Valkyrie Praetor', hp: 220, shield: 110, speed: 92, radius: 22, fireInterval: 1.45, scoreValue: 450, hullColor: Color(0xFF4C1D95), accentColor: Color(0xFFFACC15), weakness: 'beam'),
    EnemySpec(id: 19, role: EnemyRole.eliteCommander, nameEn: 'Solar Centurion', hp: 265, shield: 135, speed: 96, radius: 23, fireInterval: 1.35, scoreValue: 520, hullColor: Color(0xFF78350F), accentColor: Color(0xFFFEF08A), weakness: 'gravity'),
    EnemySpec(id: 20, role: EnemyRole.alienBio, nameEn: 'Chitin Mantis', hp: 115, shield: 35, speed: 126, radius: 18, fireInterval: 1.65, scoreValue: 260, hullColor: Color(0xFF365314), accentColor: Color(0xFFA3E635), weakness: 'plasma'),
    EnemySpec(id: 21, role: EnemyRole.alienBio, nameEn: 'Xenomorph Leviathan', hp: 175, shield: 65, speed: 98, radius: 22, fireInterval: 1.55, scoreValue: 340, hullColor: Color(0xFF4A044E), accentColor: Color(0xFFE879F9), weakness: 'explosive'),
    EnemySpec(id: 22, role: EnemyRole.battleship, nameEn: 'Destroyer Heavy', hp: 310, shield: 130, speed: 44, radius: 28, fireInterval: 1.6, scoreValue: 600, hullColor: Color(0xFF1E293B), accentColor: Color(0xFFEF4444), weakness: 'beam'),
    EnemySpec(id: 23, role: EnemyRole.battleship, nameEn: 'Void Dreadnought', hp: 420, shield: 180, speed: 40, radius: 31, fireInterval: 1.45, scoreValue: 780, hullColor: Color(0xFF0F172A), accentColor: Color(0xFF00F5FF), weakness: 'gravity'),
  ];
}

/// 20 Unique Multi-Phase Bosses with destructible sub-components.
class BossSpec {
  const BossSpec({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.coreHp,
    required this.shieldHp,
    required this.turretHp,
    required this.hullColor,
    required this.accentColor,
    required this.patternStyle,
    required this.rewardCredits,
    required this.rewardCrystals,
  });

  final int id;
  final String nameEn;
  final String nameAr;
  final double coreHp;
  final double shieldHp;
  final double turretHp;
  final Color hullColor;
  final Color accentColor;
  final int patternStyle; // 0..4 distinct phase attack scripts
  final int rewardCredits;
  final int rewardCrystals;

  static const List<BossSpec> catalog = [
    BossSpec(id: 1, nameEn: 'Orbital Warden MK-I', nameAr: 'حارس المدار MK-I', coreHp: 900, shieldHp: 320, turretHp: 260, hullColor: Color(0xFF475569), accentColor: Color(0xFF38BDF8), patternStyle: 0, rewardCredits: 450, rewardCrystals: 12),
    BossSpec(id: 2, nameEn: 'Iron Crusher Titan', nameAr: 'تايتان الساحق الحديدي', coreHp: 1200, shieldHp: 420, turretHp: 340, hullColor: Color(0xFF57534E), accentColor: Color(0xFFF59E0B), patternStyle: 1, rewardCredits: 550, rewardCrystals: 15),
    BossSpec(id: 3, nameEn: 'Nebula Weaver Queen', nameAr: 'ملكة نسّاج السديم', coreHp: 1500, shieldHp: 540, turretHp: 410, hullColor: Color(0xFF4C1D95), accentColor: Color(0xFFC084FC), patternStyle: 2, rewardCredits: 660, rewardCrystals: 18),
    BossSpec(id: 4, nameEn: 'Stratosphere Dread', nameAr: 'مدمّرة الغلاف الجوي', coreHp: 1850, shieldHp: 640, turretHp: 490, hullColor: Color(0xFF1E3A8A), accentColor: Color(0xFF60A5FA), patternStyle: 3, rewardCredits: 780, rewardCrystals: 22),
    BossSpec(id: 5, nameEn: 'Cryo-Core Behemoth', nameAr: 'عملاق النواة المتجمّدة', coreHp: 2200, shieldHp: 820, turretHp: 560, hullColor: Color(0xFF155E75), accentColor: Color(0xFF67E8F9), patternStyle: 4, rewardCredits: 900, rewardCrystals: 26),
    BossSpec(id: 6, nameEn: 'Magma Forge Colossus', nameAr: 'عملاق مصهر الصهارة', coreHp: 2600, shieldHp: 900, turretHp: 640, hullColor: Color(0xFF7C2D12), accentColor: Color(0xFFF97316), patternStyle: 0, rewardCredits: 1050, rewardCrystals: 30),
    BossSpec(id: 7, nameEn: 'Xeno-Station Overlord', nameAr: 'سيّد المحطة الفضائية', coreHp: 3050, shieldHp: 1080, turretHp: 740, hullColor: Color(0xFF3F3F46), accentColor: Color(0xFF10B981), patternStyle: 1, rewardCredits: 1200, rewardCrystals: 35),
    BossSpec(id: 8, nameEn: 'Relic Sentinel Prime', nameAr: 'الحارس الأثري الأول', coreHp: 3500, shieldHp: 1250, turretHp: 840, hullColor: Color(0xFF78350F), accentColor: Color(0xFFFACC15), patternStyle: 2, rewardCredits: 1380, rewardCrystals: 40),
    BossSpec(id: 9, nameEn: 'Event Horizon Devourer', nameAr: 'مفترس أفق الحدث', coreHp: 4000, shieldHp: 1450, turretHp: 950, hullColor: Color(0xFF1E1B4B), accentColor: Color(0xFFE879F9), patternStyle: 3, rewardCredits: 1580, rewardCrystals: 46),
    BossSpec(id: 10, nameEn: 'Chromatic Tempest Ark', nameAr: 'سفينة العاصفة الطيفية', coreHp: 4550, shieldHp: 1680, turretHp: 1080, hullColor: Color(0xFF831843), accentColor: Color(0xFFF472B6), patternStyle: 4, rewardCredits: 1800, rewardCrystals: 52),
    BossSpec(id: 11, nameEn: 'Crimson Warlord Rex', nameAr: 'أمير الحرب القرمزي', coreHp: 5150, shieldHp: 1900, turretHp: 1220, hullColor: Color(0xFF7F1D1D), accentColor: Color(0xFFEF4444), patternStyle: 0, rewardCredits: 2050, rewardCrystals: 60),
    BossSpec(id: 12, nameEn: 'Ancient Monolith Core', nameAr: 'نواة المسلة الكونية', coreHp: 5800, shieldHp: 2150, turretHp: 1380, hullColor: Color(0xFF134E4A), accentColor: Color(0xFF2DD4BF), patternStyle: 1, rewardCredits: 2350, rewardCrystals: 68),
    BossSpec(id: 13, nameEn: 'Aegis Citadel Dread', nameAr: 'قلعة إيجيس المدرّعة', coreHp: 6500, shieldHp: 2450, turretHp: 1540, hullColor: Color(0xFF334155), accentColor: Color(0xFF38BDF8), patternStyle: 2, rewardCredits: 2650, rewardCrystals: 75),
    BossSpec(id: 14, nameEn: 'Bio-Hive Empress', nameAr: 'إمبراطورة الخلية الفضائية', coreHp: 7250, shieldHp: 2700, turretHp: 1700, hullColor: Color(0xFF365314), accentColor: Color(0xFFA3E635), patternStyle: 3, rewardCredits: 3000, rewardCrystals: 84),
    BossSpec(id: 15, nameEn: 'Plasma Sovereign V', nameAr: 'سيّد البلازما V', coreHp: 8100, shieldHp: 3000, turretHp: 1900, hullColor: Color(0xFF9A3412), accentColor: Color(0xFFFDE047), patternStyle: 4, rewardCredits: 3400, rewardCrystals: 95),
    BossSpec(id: 16, nameEn: 'Quantum Phantom', nameAr: 'الشبح الكمي العملاق', coreHp: 9000, shieldHp: 3400, turretHp: 2150, hullColor: Color(0xFF312E81), accentColor: Color(0xFF818CF8), patternStyle: 0, rewardCredits: 3800, rewardCrystals: 110),
    BossSpec(id: 17, nameEn: 'Nova Leviathan', nameAr: 'لوياثان المستعر الأعظم', coreHp: 10000, shieldHp: 3800, turretHp: 2400, hullColor: Color(0xFF881337), accentColor: Color(0xFFFB7185), patternStyle: 1, rewardCredits: 4300, rewardCrystals: 125),
    BossSpec(id: 18, nameEn: 'Singularity Archon', nameAr: 'أركون الثقب الأسود', coreHp: 11200, shieldHp: 4250, turretHp: 2680, hullColor: Color(0xFF0F172A), accentColor: Color(0xFFA855F7), patternStyle: 2, rewardCredits: 4900, rewardCrystals: 145),
    BossSpec(id: 19, nameEn: 'Celestial Obliterator', nameAr: 'المدمّر السماوي', coreHp: 12600, shieldHp: 4800, turretHp: 3000, hullColor: Color(0xFF1E293B), accentColor: Color(0xFFFACC15), patternStyle: 3, rewardCredits: 5600, rewardCrystals: 170),
    BossSpec(id: 20, nameEn: 'Omega Star-Eater', nameAr: 'آكل النجوم أوميغا', coreHp: 14500, shieldHp: 5600, turretHp: 3450, hullColor: Color(0xFF090D16), accentColor: Color(0xFF00F5FF), patternStyle: 4, rewardCredits: 6800, rewardCrystals: 220),
  ];

  static BossSpec resolve(int id) {
    final idx = (id - 1).clamp(0, catalog.length - 1);
    return catalog[idx];
  }
}

/// 12 distinct cosmic regions hosting all 150 campaign missions.
class SpaceRegionSpec {
  const SpaceRegionSpec({
    required this.index,
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.bgTop,
    required this.bgBottom,
    required this.nebulaA,
    required this.nebulaB,
    required this.planetColorA,
    required this.planetColorB,
    required this.atmosphereColor,
    required this.hazardType,
    required this.missionStart,
    required this.missionEnd,
    required this.bossId,
  });

  final int index;
  final String id;
  final String nameEn;
  final String nameAr;
  final Color bgTop;
  final Color bgBottom;
  final Color nebulaA;
  final Color nebulaB;
  final Color planetColorA;
  final Color planetColorB;
  final Color atmosphereColor;
  final String hazardType; // debris, asteroid, solar, wind, ice, magma, mines, turret, gravity, ion_cloud, meteor, relic_beam
  final int missionStart;
  final int missionEnd;
  final int bossId;

  static const List<SpaceRegionSpec> catalog = [
    SpaceRegionSpec(index: 0, id: 'earth_orbit', nameEn: 'Earth Orbit', nameAr: 'مدار الأرض', bgTop: Color(0xFF030816), bgBottom: Color(0xFF0A1E3D), nebulaA: Color(0xFF0EA5E9), nebulaB: Color(0xFF1D4ED8), planetColorA: Color(0xFF0284C7), planetColorB: Color(0xFF10B981), atmosphereColor: Color(0xFF38BDF8), hazardType: 'debris', missionStart: 1, missionEnd: 12, bossId: 1),
    SpaceRegionSpec(index: 1, id: 'asteroid_belt', nameEn: 'Asteroid Belt', nameAr: 'حزام الكويكبات', bgTop: Color(0xFF09080E), bgBottom: Color(0xFF1C1624), nebulaA: Color(0xFFF59E0B), nebulaB: Color(0xFF78350F), planetColorA: Color(0xFF78716C), planetColorB: Color(0xFF44403C), atmosphereColor: Color(0xFFFBBF24), hazardType: 'asteroid', missionStart: 13, missionEnd: 25, bossId: 2),
    SpaceRegionSpec(index: 2, id: 'deep_space', nameEn: 'Deep Space Void', nameAr: 'الفضاء السحيق', bgTop: Color(0xFF02040C), bgBottom: Color(0xFF0E0A24), nebulaA: Color(0xFF6366F1), nebulaB: Color(0xFF312E81), planetColorA: Color(0xFF312E81), planetColorB: Color(0xFF1E1B4B), atmosphereColor: Color(0xFF818CF8), hazardType: 'mines', missionStart: 26, missionEnd: 37, bossId: 3),
    SpaceRegionSpec(index: 3, id: 'atmosphere', nameEn: 'Planetary Atmosphere', nameAr: 'الغلاف الجوي الكوكبي', bgTop: Color(0xFF061630), bgBottom: Color(0xFF1E3A5F), nebulaA: Color(0xFF38BDF8), nebulaB: Color(0xFFF97316), planetColorA: Color(0xFF0369A1), planetColorB: Color(0xFF0EA5E9), atmosphereColor: Color(0xFF7DD3FC), hazardType: 'wind', missionStart: 38, missionEnd: 50, bossId: 4),
    SpaceRegionSpec(index: 4, id: 'frozen_world', nameEn: 'Frozen Worlds', nameAr: 'الكواكب المتجمدة', bgTop: Color(0xFF041322), bgBottom: Color(0xFF0C2D48), nebulaA: Color(0xFF67E8F9), nebulaB: Color(0xFF0284C7), planetColorA: Color(0xFFE0F2FE), planetColorB: Color(0xFF38BDF8), atmosphereColor: Color(0xFFA5F3FC), hazardType: 'ice', missionStart: 51, missionEnd: 62, bossId: 5),
    SpaceRegionSpec(index: 5, id: 'volcanic_world', nameEn: 'Volcanic Frontier', nameAr: 'الكواكب البركانية', bgTop: Color(0xFF140507), bgBottom: Color(0xFF330C09), nebulaA: Color(0xFFEF4444), nebulaB: Color(0xFFF97316), planetColorA: Color(0xFF7C2D12), planetColorB: Color(0xFFF97316), atmosphereColor: Color(0xFFFB923C), hazardType: 'magma', missionStart: 63, missionEnd: 75, bossId: 6),
    SpaceRegionSpec(index: 6, id: 'alien_station', nameEn: 'Alien Space Stations', nameAr: 'محطات الفضائيين', bgTop: Color(0xFF040F12), bgBottom: Color(0xFF0B2529), nebulaA: Color(0xFF10B981), nebulaB: Color(0xFF06B6D4), planetColorA: Color(0xFF1E293B), planetColorB: Color(0xFF0F766E), atmosphereColor: Color(0xFF34D399), hazardType: 'mines', missionStart: 76, missionEnd: 87, bossId: 7),
    SpaceRegionSpec(index: 7, id: 'abandoned_civ', nameEn: 'Abandoned Civilizations', nameAr: 'الحضارات المندثرة', bgTop: Color(0xFF0F0B06), bgBottom: Color(0xFF261C0E), nebulaA: Color(0xFFEAB308), nebulaB: Color(0xFFB45309), planetColorA: Color(0xFF92400E), planetColorB: Color(0xFF451A03), atmosphereColor: Color(0xFFFDE047), hazardType: 'debris', missionStart: 88, missionEnd: 100, bossId: 8),
    SpaceRegionSpec(index: 8, id: 'black_hole', nameEn: 'Black Hole Horizon', nameAr: 'أفق الثقب الأسود', bgTop: Color(0xFF04010A), bgBottom: Color(0xFF1A072E), nebulaA: Color(0xFFA855F7), nebulaB: Color(0xFFEC4899), planetColorA: Color(0xFF020108), planetColorB: Color(0xFF7E22CE), atmosphereColor: Color(0xFFE879F9), hazardType: 'gravity', missionStart: 101, missionEnd: 112, bossId: 9),
    SpaceRegionSpec(index: 9, id: 'nebula_clouds', nameEn: 'Chromatic Nebulas', nameAr: 'سحب السديم المضيئة', bgTop: Color(0xFF14051C), bgBottom: Color(0xFF2C0B36), nebulaA: Color(0xFFF472B6), nebulaB: Color(0xFF38BDF8), planetColorA: Color(0xFF9D174D), planetColorB: Color(0xFF6366F1), atmosphereColor: Color(0xFFF9A8D4), hazardType: 'ion_cloud', missionStart: 113, missionEnd: 125, bossId: 10),
    SpaceRegionSpec(index: 10, id: 'hostile_system', nameEn: 'Hostile Star System', nameAr: 'النظام النجمي المعادي', bgTop: Color(0xFF160409), bgBottom: Color(0xFF380914), nebulaA: Color(0xFFDC2626), nebulaB: Color(0xFF7F1D1D), planetColorA: Color(0xFF991B1B), planetColorB: Color(0xFF450A0A), atmosphereColor: Color(0xFFF87171), hazardType: 'meteor', missionStart: 126, missionEnd: 137, bossId: 11),
    SpaceRegionSpec(index: 11, id: 'ancient_structures', nameEn: 'Ancient Cosmic Structures', nameAr: 'الهياكل الكونية القديمة', bgTop: Color(0xFF020B12), bgBottom: Color(0xFF062130), nebulaA: Color(0xFF00F5FF), nebulaB: Color(0xFFFACC15), planetColorA: Color(0xFF0F172A), planetColorB: Color(0xFF0284C7), atmosphereColor: Color(0xFF00F5FF), hazardType: 'relic_beam', missionStart: 138, missionEnd: 150, bossId: 20),
  ];

  static SpaceRegionSpec forMission(int missionId) {
    for (final r in catalog) {
      if (missionId >= r.missionStart && missionId <= r.missionEnd) return r;
    }
    return catalog.first;
  }
}

/// 13 Collectible in-combat power-ups.
class SpacePowerUpId {
  static const int tripleShot = 0;
  static const int rapidFire = 1;
  static const int invincibility = 2;
  static const int shieldRestore = 3;
  static const int healthRestore = 4;
  static const int damageMult = 5;
  static const int missileBarrage = 6;
  static const int companionDrones = 7;
  static const int timeSlow = 8;
  static const int energyRegen = 9;
  static const int magnet = 10;
  static const int areaNova = 11;
  static const int superWeapon = 12;

  static const int count = 13;

  static const List<String> tags = [
    '3X',
    'SPD',
    'INV',
    'SHD',
    '+HP',
    'DMG',
    'MSL',
    'DRN',
    'SLO',
    'ENG',
    'MAG',
    'NVA',
    'SUP',
  ];

  static const List<Color> colors = [
    Color(0xFF38BDF8),
    Color(0xFFFACC15),
    Color(0xFFFFFFFF),
    Color(0xFF22D3EE),
    Color(0xFF22C55E),
    Color(0xFFEF4444),
    Color(0xFFF97316),
    Color(0xFF10B981),
    Color(0xFF818CF8),
    Color(0xFF60A5FA),
    Color(0xFFA855F7),
    Color(0xFFEC4899),
    Color(0xFF00F5FF),
  ];
}

/// Deterministic mission definition across all 150 campaign levels + 10 modes.
class SpaceMissionConfig {
  const SpaceMissionConfig({
    required this.missionId,
    required this.mode,
    required this.region,
    required this.seed,
    required this.waveCount,
    required this.difficultyScale,
    required this.hasBoss,
    required this.bossSpec,
    required this.timeLimitSec,
    required this.hardcore,
    required this.elite,
    required this.rewardCredits,
    required this.rewardCrystals,
    required this.rewardXp,
  });

  final int missionId;
  final String mode; // campaign, endless, boss_rush, time_attack, daily, weekly, elite, hardcore, procedural, training
  final SpaceRegionSpec region;
  final int seed;
  final int waveCount;
  final double difficultyScale;
  final bool hasBoss;
  final BossSpec? bossSpec;
  final double timeLimitSec;
  final bool hardcore;
  final bool elite;
  final int rewardCredits;
  final int rewardCrystals;
  final int rewardXp;

  static SpaceMissionConfig resolve({
    required String mode,
    required int missionId,
    int seed = 20261229,
  }) {
    final mId = missionId.clamp(1, 150);
    final region = SpaceRegionSpec.forMission(mId);
    final isMidBoss = mId % 8 == 0;
    final isRegionBoss = mId == region.missionEnd;
    final rng = math.Random(seed ^ (mId * 7919));

    switch (mode) {
      case 'boss_rush':
        final bId = ((mId - 1) % 20) + 1;
        return SpaceMissionConfig(
          missionId: mId,
          mode: mode,
          region: SpaceRegionSpec.catalog[(bId - 1) % 12],
          seed: seed ^ (bId * 997),
          waveCount: 1,
          difficultyScale: 1.0 + bId * 0.14,
          hasBoss: true,
          bossSpec: BossSpec.resolve(bId),
          timeLimitSec: 0,
          hardcore: false,
          elite: false,
          rewardCredits: 400 + bId * 120,
          rewardCrystals: 15 + bId * 4,
          rewardXp: 250 + bId * 40,
        );
      case 'endless':
        return SpaceMissionConfig(
          missionId: mId,
          mode: mode,
          region: SpaceRegionSpec.catalog[(mId - 1) % 12],
          seed: seed ^ (mId * 313),
          waveCount: 999,
          difficultyScale: 1.0 + (mId - 1) * 0.12,
          hasBoss: true,
          bossSpec: BossSpec.resolve(((mId - 1) % 20) + 1),
          timeLimitSec: 0,
          hardcore: false,
          elite: false,
          rewardCredits: 300,
          rewardCrystals: 12,
          rewardXp: 200,
        );
      case 'time_attack':
        return SpaceMissionConfig(
          missionId: mId,
          mode: mode,
          region: region,
          seed: seed ^ (mId * 601),
          waveCount: 4,
          difficultyScale: 1.15 + mId * 0.018,
          hasBoss: true,
          bossSpec: BossSpec.resolve(((mId - 1) % 20) + 1),
          timeLimitSec: 90.0,
          hardcore: false,
          elite: false,
          rewardCredits: 420 + mId * 14,
          rewardCrystals: 14 + (mId ~/ 10),
          rewardXp: 240 + mId * 6,
        );
      case 'daily':
      case 'weekly':
      case 'procedural':
        final regIdx = rng.nextInt(12);
        final bossIdx = rng.nextInt(20) + 1;
        final isWeekly = mode == 'weekly';
        return SpaceMissionConfig(
          missionId: mId,
          mode: mode,
          region: SpaceRegionSpec.catalog[regIdx],
          seed: seed,
          waveCount: isWeekly ? 6 : 4,
          difficultyScale: isWeekly ? 1.85 : 1.35,
          hasBoss: true,
          bossSpec: BossSpec.resolve(bossIdx),
          timeLimitSec: 0,
          hardcore: false,
          elite: isWeekly,
          rewardCredits: isWeekly ? 1400 : 620,
          rewardCrystals: isWeekly ? 45 : 22,
          rewardXp: isWeekly ? 650 : 320,
        );
      case 'training':
        return SpaceMissionConfig(
          missionId: 1,
          mode: mode,
          region: SpaceRegionSpec.catalog[0],
          seed: 777,
          waveCount: 3,
          difficultyScale: 0.65,
          hasBoss: false,
          bossSpec: null,
          timeLimitSec: 0,
          hardcore: false,
          elite: false,
          rewardCredits: 120,
          rewardCrystals: 4,
          rewardXp: 80,
        );
      default:
        // campaign, elite, hardcore
        final isElite = mode == 'elite';
        final isHardcore = mode == 'hardcore';
        final bossWanted = isRegionBoss || isMidBoss || mId == 1;
        final bossId = isRegionBoss
            ? region.bossId
            : (((mId * 20) ~/ 151) + 1).clamp(1, 20);
        final baseDiff = (0.78 + (mId - 1) * 0.026) *
            (isElite ? 1.45 : (isHardcore ? 1.65 : 1.0));
        return SpaceMissionConfig(
          missionId: mId,
          mode: mode,
          region: region,
          seed: seed ^ (mId * 4999),
          waveCount: 3 + (mId ~/ 35).clamp(0, 3),
          difficultyScale: baseDiff,
          hasBoss: bossWanted,
          bossSpec: bossWanted ? BossSpec.resolve(bossId) : null,
          timeLimitSec: 0,
          hardcore: isHardcore,
          elite: isElite,
          rewardCredits: (140 + mId * 18) * (isHardcore ? 2 : (isElite ? 2 : 1)),
          rewardCrystals: (5 + mId ~/ 8) * (isHardcore ? 2 : 1),
          rewardXp: (90 + mId * 8) * (isHardcore ? 2 : 1),
        );
    }
  }
}
