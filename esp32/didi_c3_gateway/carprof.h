#pragma once
#include <stdint.h>
// โปรไฟล์รถ 1 คัน (เก็บใน NVS "car0".."car5"): key = VIN หรือลายนิ้วมือ · bad/good = บิตค่าหลัก (05 0F 42 67 68)
struct CarProf { uint32_t magic; char key[20]; uint8_t proto, bad, good, learned; uint32_t seen; };
