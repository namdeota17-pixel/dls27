#include <cstdint>
#include "DLS27Offsets.h"

namespace {

uintptr_t gBaseAddr = 0;
bool gFreezeTime = false;
bool gInfStaminaHome = false;
bool gDrainStaminaAI = false;

uintptr_t GetMainImageBase() {
    if (gBaseAddr != 0) return gBaseAddr;
    // Trên iOS thực tế, có thể gán runtime base qua hàm export hoặc quét dyld header
    return 0;
}

template <typename T>
inline T* PtrAt(uint64_t rva) {
    uintptr_t base = GetMainImageBase();
    if (!base || rva == DLS27::UNSET_RVA) return nullptr;
    return reinterpret_cast<T*>(base + rva);
}

bool IsInActiveMatch() {
    auto* inMatch = PtrAt<uint8_t>(DLS27::RVA_IN_MATCH_FLAG);
    return (inMatch != nullptr && *inMatch != 0);
}

} // namespace

extern "C" {

void DLS27_SetBaseAddress(uintptr_t base) {
    gBaseAddr = base;
}

void DLS27_SetToggles(bool freezeTime, bool infStaminaHome, bool drainStaminaAI) {
    gFreezeTime = freezeTime;
    gInfStaminaHome = infStaminaHome;
    gDrainStaminaAI = drainStaminaAI;
}

void DLS27_TriggerEndHalf(void) {
    if (!IsInActiveMatch()) return;
    auto* timer = PtrAt<int32_t>(DLS27::RVA_HALF_TIMER_TICKS);
    auto* stoppage = PtrAt<int32_t>(DLS27::RVA_STOPPAGE_TICKS);
    auto* trigger = PtrAt<uint8_t>(DLS27::RVA_END_HALF_TRIGGER);
    if (timer && stoppage && trigger) {
        *stoppage = 0;
        *timer = -1000;
        *trigger = 1;
    }
}

void DLS27_AddHomeGoals(int delta) {
    if (!IsInActiveMatch()) return;
    auto* encHome = PtrAt<uint8_t>(DLS27::RVA_SCORE_HOME_ENC);
    auto* encAway = PtrAt<uint8_t>(DLS27::RVA_SCORE_AWAY_ENC);
    auto* xorKey = PtrAt<uint8_t>(DLS27::RVA_SCORE_XOR_KEY);
    auto* checksum = PtrAt<uint8_t>(DLS27::RVA_SCORE_CHECKSUM);
    auto* seedA = PtrAt<uint8_t>(DLS27::RVA_CHECKSUM_SEED_A);
    auto* seedB = PtrAt<uint8_t>(DLS27::RVA_CHECKSUM_SEED_B);
    if (!encHome || !encAway || !xorKey || !checksum || !seedA || !seedB) return;

    uint8_t key = *xorKey;
    uint8_t home = (*encHome) ^ key;
    uint8_t away = (*encAway) ^ key;

    int newHome = static_cast<int>(home) + delta;
    if (newHome > 99) newHome = 99;
    home = static_cast<uint8_t>(newHome);

    *encHome = home ^ key;
    *checksum = (*seedA) ^ static_cast<uint8_t>(home + away) ^ (*seedB);
}

void DLS27_Tick(void) {
    if (!IsInActiveMatch()) return;

    if (gFreezeTime) {
        auto* subTick = PtrAt<int32_t>(DLS27::RVA_SUBTICK_ACCUM);
        if (subTick) *subTick = 0;
    }

    if (gInfStaminaHome || gDrainStaminaAI) {
        auto* players = PtrAt<uintptr_t>(DLS27::RVA_PLAYER_PTR_ARRAY);
        if (players) {
            for (int i = 0; i < 22; ++i) {
                uintptr_t p = players[i];
                if (p < 0x100000000ULL) continue;
                auto* stamina = reinterpret_cast<int32_t*>(p + DLS27::OFF_PLAYER_STAMINA);
                if (i < 11 && gInfStaminaHome) {
                    *stamina = DLS27::STAMINA_MAX;
                } else if (i >= 11 && gDrainStaminaAI) {
                    *stamina = DLS27::STAMINA_MIN;
                }
            }
        }
    }
}

__attribute__((constructor))
static void DLS27CoreInit(void) {
    // Khởi tạo nhẹ khi thư viện được nạp vào tiến trình
}

}
