#pragma once
#include <cstdint>

namespace DLS27 {
    // Verified from dls27_dump.txt — DLS 2027 iOS (build 20261201, ImageBase 0x100000000)
    constexpr uint64_t UNSET_RVA = 0xFFFFFFFFFFFFFFFFULL;

    // Match State & Timer (FUN_1007affdc)
    constexpr uint64_t RVA_IN_MATCH_FLAG       = 0x21828d4; // uint8_t (!= 0 when in match)
    constexpr uint64_t RVA_MATCH_PLAY_STATE    = 0x2182714; // int32_t (1 = active play)
    constexpr uint64_t RVA_HALF_TIMER_TICKS    = 0x218433c; // int32_t (counts down)
    constexpr uint64_t RVA_SUBTICK_ACCUM       = 0x2184348; // int32_t (0..0x78)
    constexpr uint64_t RVA_STOPPAGE_TICKS      = 0x218434c; // int32_t
    constexpr uint64_t RVA_HALF_INDEX          = 0x2184364; // uint8_t (0=H1, 1=H2, 2=ET1, 3=ET2)
    constexpr uint64_t RVA_END_HALF_TRIGGER    = 0x2184365; // uint8_t (1 = trigger whistle)

    // Players & Stamina (FUN_1007affdc)
    constexpr uint64_t RVA_PLAYER_PTR_ARRAY    = 0x2153dd0; // uintptr_t[22] (0..10 Home, 11..21 Away)
    constexpr uint64_t OFF_PLAYER_STAMINA      = 0x924;     // int32_t
    constexpr int32_t  STAMINA_MAX             = 0x927c;    // 37500
    constexpr int32_t  STAMINA_MIN             = 0x47c7;    // 18375

    // Score & Checksum (FUN_10070c094 & FUN_10070440c)
    constexpr uint64_t RVA_SCORE_HOME_ENC      = 0x21828c8; // uint8_t
    constexpr uint64_t RVA_SCORE_AWAY_ENC      = 0x21828c9; // uint8_t
    constexpr uint64_t RVA_SCORE_XOR_KEY       = 0x21828ca; // uint8_t
    constexpr uint64_t RVA_SCORE_CHECKSUM      = 0x21828cb; // uint8_t
    constexpr uint64_t RVA_CHECKSUM_SEED_A     = 0x215d3f0; // uint8_t
    constexpr uint64_t RVA_CHECKSUM_SEED_B     = 0x2161618; // uint8_t

    // Pending verification (do not enable until dumped)
    constexpr uint64_t OFF_PLAYER_POS_XYZ      = UNSET_RVA;
    constexpr uint64_t RVA_BALL_OBJECT_PTR     = UNSET_RVA;
    constexpr uint64_t RVA_BAN_RESET_FUNC      = UNSET_RVA;
}
