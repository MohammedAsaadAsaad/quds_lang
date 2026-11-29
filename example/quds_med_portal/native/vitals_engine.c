#include <stdint.h>

/*
 * Native C Clinical Vitals & NEWS2 Scoring Engine for Quds Med Portal.
 * Compiled into native/libquds_vitals.so and loaded declaratively from
 * quds_web.yaml under `native: vitals:` with zero Dart FFI boilerplate.
 */

int64_t engine_version(void) {
    return 202604;
}

int32_t news2_score(int32_t hr, int32_t spo2, int32_t sys_bp) {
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

double shock_index(int32_t hr, int32_t sys_bp) {
    if (sys_bp <= 0) return 0.0;
    double ratio = (double)hr / (double)sys_bp;
    return ((double)((int64_t)(ratio * 100.0 + 0.5))) / 100.0;
}

const char* triage_tier(int32_t news2) {
    if (news2 >= 7) return "CRITICAL";
    if (news2 >= 5) return "URGENT";
    return "STABLE";
}
