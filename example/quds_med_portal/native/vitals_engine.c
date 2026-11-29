#include <stdint.h>

#ifdef _WIN32
#define QUDS_EXPORT __declspec(dllexport)
#else
#define QUDS_EXPORT
#endif

/*
 * Native C Clinical Vitals, Hemodynamics & Renal Dosing Engine for Quds Med Portal.
 * Compiled into native/libquds_vitals.so (.dylib / quds_vitals.dll) and loaded
 * declaratively from quds_web.yaml under `native: vitals:` with zero Dart FFI boilerplate.
 */

QUDS_EXPORT int64_t engine_version(void) {
    return 202605;
}

QUDS_EXPORT int32_t news2_score(int32_t hr, int32_t spo2, int32_t sys_bp) {
    int32_t score = 0;

    if (hr <= 40 || hr >= 131) {
        score += 3;
    } else if (hr >= 111) {
        score += 2;
    } else if (hr <= 50 || hr >= 91) {
        score += 1;
    }

    if (spo2 <= 91) {
        score += 3;
    } else if (spo2 <= 93) {
        score += 2;
    } else if (spo2 <= 95) {
        score += 1;
    }

    if (sys_bp <= 90 || sys_bp >= 220) {
        score += 3;
    } else if (sys_bp <= 100) {
        score += 2;
    } else if (sys_bp <= 110) {
        score += 1;
    }

    return score;
}

QUDS_EXPORT double shock_index(int32_t hr, int32_t sys_bp) {
    if (sys_bp <= 0) return 0.0;
    double ratio = (double)hr / (double)sys_bp;
    return ((double)((int64_t)(ratio * 100.0 + 0.5))) / 100.0;
}

/* Mean Arterial Pressure: MAP = (SBP + 2 * DBP) / 3 */
QUDS_EXPORT double mean_arterial_pressure(int32_t sys_bp, int32_t dia_bp) {
    double map = ((double)sys_bp + 2.0 * (double)dia_bp) / 3.0;
    return ((double)((int64_t)(map * 10.0 + 0.5))) / 10.0;
}

/* Renal dosing adjustment factor based on eGFR (mL/min/1.73m^2) */
QUDS_EXPORT double renal_dose_factor(int32_t gfr) {
    if (gfr >= 60) return 1.0;
    if (gfr >= 45) return 0.75;
    if (gfr >= 30) return 0.50;
    if (gfr >= 15) return 0.35;
    return 0.25;
}

/* Body Mass Index: weight(kg) / (height(m)^2) */
QUDS_EXPORT double bmi_calc(double weight_kg, double height_cm) {
    if (height_cm <= 0.0) return 0.0;
    double h_m = height_cm / 100.0;
    double bmi = weight_kg / (h_m * h_m);
    return ((double)((int64_t)(bmi * 10.0 + 0.5))) / 10.0;
}

QUDS_EXPORT const char* triage_tier(int32_t news2) {
    if (news2 >= 7) return "CRITICAL";
    if (news2 >= 5) return "URGENT";
    return "STABLE";
}
