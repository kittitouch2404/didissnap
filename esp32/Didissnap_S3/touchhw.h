// touchhw.h — ทัชของบอร์ดที่เลือก (ชื่อเดียวกัน tch:: ทั้ง Waveshare 7B และ VIEWE 4.3")
#pragma once
#include "board.h"
#if DIDI_7B
#include "ws7b.h"
namespace tch = ws7b;
#elif DIDI_VW43
#include "vw43.h"
namespace tch = vw43;
#endif
