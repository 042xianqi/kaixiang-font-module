# final.ttf 独立验证报告

- final.ttf: 59909780 B  sha256=5c2719f30d47be34c887ff7df58efc4e5b0f16f117a6e57c19a5a752a57c640a
- MiSansLatinVF.ttf: 112532 B  sha256=1f04b09eb3f90edad268366ef1740846ac5a700311b00da402a48efc0c018def

## 墨量对比（31 字样本, 180px, vs 小米150 基准）

| wght | 平均偏差 | 中位偏差 | MAD |
|---|---|---|---|
| 150 | -0.20% | +0.00% | 1.55% |
| 200 | +0.01% | +0.21% | 1.23% |
| 250 | +0.54% | +0.05% | 1.06% |
| 305 | -0.20% | -0.19% | 0.59% |
| 330 | +0.39% | +0.40% | 0.60% |
| 380 | -0.42% | -0.51% | 0.66% |
| 450 | -0.13% | -0.08% | 0.47% |
| 520 | -0.13% | -0.13% | 0.41% |
| 630 | +0.12% | +0.08% | 0.34% |
| 700 | -0.10% | -0.10% | 0.34% |

默认档(无坐标) MAD=0.60%

## 断言

- PASS 全字形解析 glyphs=48744
- PASS glyph 数 == cn(48744) 48744 vs 48744
- PASS fvar 150/330/700 (150.0, 330.0, 700.0)
- PASS instances 10 档 [150.0, 200.0, 250.0, 305.0, 330.0, 380.0, 450.0, 520.0, 630.0, 700.0]
- PASS usWeightClass=330 330
- PASS avar 存在 segs=10
- PASS nameID6=MiSansVF MiSansVF
- PASS nameID1=MiSans MiSans
- PASS Latin psname=MiSansLatinVF MiSansLatinVF
- PASS head yMin/yMax -269/1023 -269/1023
- PASS hhea 1044/-282/0 1044/-282/0
- PASS OS/2 typo/win/fsSel (890, -110, 326, 1044, 282, 64)
- PASS ASCII 95 码位拓扑 ≡ latin_小米150 same=95 diff=0 miss=0 
- PASS ASCII 字形来自小米150（≠cn 原字形） changed=5/5
- PASS 中文拓扑 ≡ cn 10.25（7 字抽查） same=7 diff=0
- PASS 墨量 300-700 档 MAD ≤ 2% 超标: []
- PASS 默认档(无坐标) MAD ≤ 2% MAD=0.60% mean=+0.39%
