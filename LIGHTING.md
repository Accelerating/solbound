# 光影与性能验证

## 本机回放

运行 `pnpm dev --local`，保持测试页在前台，每次只打开一条航线。

- [14 个目的地](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys) · [轻量版关闭 HDR](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&mode=lite&hdr=0) · [九条专用航线](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&passes=1)
- 固定回放链接可加 `&startup=1` 单测首帧，或加 `&diagnose=1` 排查慢帧。

## 地球轨道海面

[非洲西岸](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=earth&view=ocean) · [南美洲](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=earth&view=ocean&lon=-62) · [轻量关闭 HDR](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=earth&view=ocean&mode=lite&hdr=0) · [海面 24 米](http://127.0.0.1:5173/tools/flight-bench.html?case=surface&body=earth&height=24&lat=-20&lon=-25)

轨道机位固定在南纬 12°、高度 3100 千米，默认东经 3°。海面反光按视角与海面纹理变化，云影削弱直射光。2027-01-02 在 Mac 的 Ego Lite 中对照修改前后截图，非洲西岸开阔海面的圆形白斑消失，近海浪尖仍能看见细碎反光。轻量档使用程序化陆海分布。

1280 × 720 高画质，预热 30 帧再采样 60 帧。非洲西岸均衡档修改前帧间隔中位数 33.3 毫秒，修改后三轮为 33.7、34.2、34.7 毫秒，最长分别为 124.8、182.8、130.5 毫秒，第二轮开启诊断。南美洲均衡档与轻量档默认机位的中位数均为 33.3 毫秒。慢帧原因及连续转向时的表现待复查。

## 木卫一火山

[850 千米双火山](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=io&lat=3.16491&lon=-122.8686&km=850) · [63 千米盆地](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=io&lat=3.16491&lon=-122.8686&km=63) · [6 千米熔岩湖](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=io&lat=3.16491&lon=-122.8686&km=6) · [6 千米斜看小火山](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=io&view=shield) · [地面方向](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=io&seconds=24)

原先轨道以噪声绘制发光环，近景仅在专用航线保留熔岩。现将原轨道分布中的 103 处火山中心固定为游戏经纬度，与专用航线的小火山共用坑形和岩浆分布。坑壁、盆底和小火山溢流缺口参与碰撞。岩壳裂缝和熔岩亮度是材质效果，着陆规则保持不变。

2027-01-02 在 Mac 的 Ego Lite 上以[右侧火山均衡档](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=io&lat=3.16491&lon=-122.8686)和[左侧火山轻量档](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=io&lat=-2.73116&lon=-132.75369&mode=lite&hdr=0)分别自动下降、着陆并起飞。每条回放 1528 个物理步，抽查 132 帧。两次落点与目标中心相距约 12 米和 0 米（取整至米）。[专用航线](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=io&passes=1)完成 1983 个物理步，抽查 170 帧。全部 WebGPU 管线编译通过。

6 千米斜看小火山的固定机位采用 1280 × 720 均衡高画质，预热 30 帧再采样 60 帧，帧间隔中位数 37.5 毫秒，P95 为 46.9 毫秒，最大值 47.8 毫秒。

`node --test test/satellites.test.js` 检查全部活动火山的局部坐标与范围、两座大火山的坑缘高差、自动着陆和背景地形重复处。Windows 的低空稳定性待复测。

## 太阳掠飞

[日珥丝束](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=sun&seconds=23.8&mode=lite) · [黑子边缘](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=sun&seconds=28.5) · [舷窗烧蚀](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=sun&seconds=40) · [完整航线回放](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=sun&passes=1) · [手动试飞](README.md#致命进近试飞)

2027-01-02 在 Mac 的 Ego Lite 上，31 条 WebGPU 管线编译通过。均衡与轻量关闭 HDR 的航线回放均完成 2664 个物理步，经过轨道、下降、失控和坠亡。另在游戏中验证均衡掠飞时能转头，轻量高速直冲和均衡掠飞均进入白屏与飞行记录仪。开发时曾遇到旧模块和图形设备断开提示，强制刷新后通过，后续普通导航也能进入掠飞。

1280 × 720 固定机位各预热 30 帧、采样 60 帧。第 23.8 秒轻量模式的帧间隔中位数为 33.3 毫秒，P95 为 38.7 毫秒，最大值 109.8 毫秒。第 40 秒均衡模式的中位数为 33.3 毫秒，P95 为 35.3 毫秒。两处景物不同，不能据此比较画质档位的快慢。轻量模式偶发慢帧与 Windows 表现待复测。

`node --test test/solar.test.js` 覆盖 30、60、120、144 Hz 下的掠飞接续、回望时的轨迹、不同入射速度的熔毁时间和高速直冲的深度边界。

## 木星大红斑

[云顶](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=jupiter&seconds=26) · [深渊](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=jupiter&seconds=28) · [雷暴](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=jupiter&seconds=39.05) · [断电后](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=jupiter&seconds=47.7) · [内爆](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=jupiter&seconds=49.12) · [均衡回放](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=jupiter&passes=1) · [轻量回放](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=jupiter&passes=1&mode=lite&hdr=0) · [手动试飞](README.md#致命进近试飞)

木星的深渊是为这条航线设计的云层开口，位置固定在大红斑内部。按 60 Hz 从进近起点步进，23.58 秒推力开始衰减，31.60 秒失控。第三轮放电最亮，之后三轮逐渐减弱。45.87 秒后再无闪电，46.20 秒仪表断电，49.60 秒坠亡。飞行记录仪保留断电前的读数。深度和压力用于游戏演出。

2027-01-02 在 Mac 的 Ego Lite 上，31 条 WebGPU 管线编译通过。均衡及轻量关闭 HDR 两档均完成 2976 个物理步，每档抽取 250 帧检查轨道、下降、失控和坠亡。另在主机浏览器中通过局域网 HTTPS 打开云顶前入口，确认从自动下降进入风暴眼，仪表断电后黑屏，随后显示「信号丢失」。该次记录仪最后位置为云下 282 千米，原因为舱体内爆。

固定机位使用均衡高画质、1280 × 720，各预热 30 帧再采样 60 帧，表中为帧间隔，单位毫秒。

| 机位 | 中位数 | P95 | 最大值 |
| --- | ---: | ---: | ---: |
| 26 秒云顶 | 36.5 | 45.4 | 46.3 |
| 28 秒深渊 | 46.4 | 62.6 | 66.5 |
| 39.05 秒雷暴 | 46.4 | 56.8 | 64.1 |

调整前的旧版在第 28 秒测得中位数 55.5 毫秒，P95 为 64.7 毫秒。新版该时刻的飞行高度和视角有变化。深渊和闪电附近仍有慢帧，Windows 表现与实际耳机听感待验证。自动测试覆盖 30、60、120 Hz 下的坠落、最后一轮放电与黑暗时长，以及开启天体自转后的进近位置。

## 土星云顶分离

[金色云海](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=saturn&seconds=47) · [分离近景](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=saturn&seconds=50.5) · [主船与 B 环](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=saturn&seconds=51.8) · [发动机余光](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=saturn&seconds=55.3) · [最后一盏灯](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=saturn&seconds=57.1) · [均衡回放](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=saturn&passes=1) · [轻量回放](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=saturn&passes=1&mode=lite&hdr=0) · [手动试飞](README.md#致命进近试飞)

以 60 Hz 无操作步进，完整航线第 42.00 秒开始衰减推力，47.62 秒失控，48.32 秒左舷失去推力，49.38 秒座舱分离。分离深度从约 89 千米提前到 4.4 千米。56.70 秒记录仪停止更新，60.22 秒坠亡。贴云段采用专用的下沉和侧向滑行曲线。遮挡按主船相对位置、坠落进度和云下深度近似，手动直落的构图和分离深度会不同。

2027-01-02 在 Mac 的 Ego Lite 上，31 条 WebGPU 管线编译通过。均衡及轻量关闭 HDR 各完成 3613 个物理步、抽查 306 帧，均经过轨道、下降、失控、坠亡。另从游戏的云海前入口试飞，失控后按方向键，黑屏后出现「信号丢失」。记录仪显示云下 64 千米、18 千米每秒、6.1 bar，故障为风切变导致座舱分离。开发时曾遇到浏览器复用旧模块导致管线编译失败，强制刷新后正常。

均衡高画质、1280 × 720 固定机位预热 30 帧后采样 60 帧。帧间隔单位为毫秒。

| 机位 | 中位数 | P95 | 最大值 |
| --- | ---: | ---: | ---: |
| 47 秒云海 | 33.3 | 34.1 | 50.4 |
| 51.8 秒主船与光环 | 33.3 | 49.9 | 50.2 |
| 55.3 秒余光 | 33.3 | 50.0 | 118.0 |

55.3 秒两次复测的 P95 为 49.6、34.3 毫秒，最大值 50.9、50.7 毫秒。仍需跟踪偶发慢帧、实际耳机听感和 Windows 表现。自动测试覆盖 30、60、120、144 Hz 下分离深度、失控速度连续性及主船朝向 B 环的交点，另检查提前转头和动力接管。

## 天王星极冠

[竖直暗环](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=uranus&seconds=8.5) · [浅青极冠](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=uranus&seconds=41) · [窗角霜枝](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=uranus&seconds=47) · [断电后](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=uranus&seconds=51) · [顶部支撑](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=uranus&seconds=53.2) · [均衡回放](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=uranus&passes=1) · [轻量回放](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=uranus&passes=1&mode=lite&hdr=0) · [手动试飞](README.md#致命进近试飞)

按 60 Hz 无操作步进，第 10 秒从贝塔环与埃塔环之间穿过，23 秒转入下降，36.25 秒开始损失推力，42.50 秒失控，44.90 秒仪表提示结霜。48.55 秒主电源离线，49.57 秒仪表熄灭。52.50 秒顶部支撑屈曲，53.73 秒窗台和侧框内折，54.72 秒舱壁合拢，55.10 秒坠亡。模拟保留三次远处放电，浓雾在断电前遮住后两次。冰晶闪光按局部天空方向与旋转晶面计算，霜枝固定在舷窗上。

2027-01-02 在 Mac 的 Ego Lite 上，31 条 WebGPU 管线编译通过。均衡与轻量关闭 HDR 两档各完成 3306 个物理步、抽查 279 帧，均通过轨道、下降、失控和坠亡。另从云带前入口试飞，在温控失效后按住左方向键至结霜。仪表熄灭后进入「信号丢失」，记录仪显示云下 110 千米、19 千米每秒、15.0 bar，原因为座舱受压坍塌。

均衡高画质、1280 × 720 固定机位预热 30 帧后采样 60 帧，帧间隔单位为毫秒。

| 机位 | 中位数 | P95 | 最大值 |
| --- | ---: | ---: | ---: |
| 41 秒极冠 | 33.4 | 35.2 | 50.1 |
| 47 秒结霜 | 33.3 | 49.4 | 51.7 |
| 51 秒断电后 | 33.3 | 35.1 | 50.9 |
| 53.2 秒顶部支撑 | 33.3 | 35.2 | 50.2 |

自动测试覆盖暗环姿态、太阳方位、提前转头、手动脱离以及 30、60、120、144 Hz 的降温、断电和结构故障时序。结霜时的慢帧、Windows 表现和耳机听感仍需复测。

## 海王星暗斑

[暗斑](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=neptune&seconds=8) · [银白急流](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=neptune&seconds=27) · [贴近云峰](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=neptune&seconds=30) · [裂纹](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=neptune&seconds=39.4) · [破窗前](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=neptune&seconds=41.47) · [风暴灌入](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=neptune&seconds=42) · [均衡回放](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=neptune&passes=1) · [轻量回放](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&body=neptune&passes=1&mode=lite&hdr=0) · [手动试飞](README.md#致命进近试飞)

轨道与近景共用暗斑的椭圆坐标。飞船沿北缘下降，右侧急流上方的冰雾随云峰起伏。按 60 Hz 从航线起点步进，32.50 秒失控，34.05、36.07、38.67 秒冰晶击中右舷。第三处裂纹向前两处延伸。41.50 秒破窗，42.53 秒记录仪停写，45.10 秒坠亡。按失控进度触发撞击、玻璃开裂、窗框变形、碎片和声音。玻璃破开前 41.47 秒的固定机位未见碎片，41.70 秒可见碎片从右舷飞出。

2027-01-02 在 Mac 的 Ego Lite 上，31 条 WebGPU 管线编译通过。均衡及轻量关闭 HDR 各完成 2706 个物理步、229 帧抽样，经过轨道、下降、失控和坠亡。开发期间浏览器曾混用新旧模块，强制刷新后通过。离线双声道渲染中，三次撞击与破窗后各 110 毫秒内的右声道均方根电平都高于左声道，实际听感和设备延迟待确认。

固定机位为 1280 × 720 高画质，各预热 30 帧再采样 60 帧。下表为帧间隔，单位毫秒。

| 机位 | 中位数 | P95 | 最大值 |
| --- | ---: | ---: | ---: |
| 27 秒均衡 | 33.3 | 35.3 | 51.0 |
| 27 秒轻量关闭 HDR | 33.3 | 50.2 | 50.4 |
| 42 秒均衡 | 33.3 | 35.4 | 49.9 |
| 42 秒轻量关闭 HDR | 33.4 | 49.3 | 124.4 |
| 42 秒轻量关闭 HDR，开启诊断复测 | 33.3 | 50.0 | 99.5 |

海王星低于 45 千米且风暴管线就绪后跳过被云层完全遮挡的轨道背景，深入浓雾后逐步增大采样间距。42 秒均衡机位的中位数从 47.2 降到 33.3 毫秒。轻量档两次均有 3 帧超过 50 毫秒，偶发慢帧原因和 Windows 表现待查。

## 高速飞行视角

[前视](http://127.0.0.1:5173/?view=cruise&mode=balanced) · [右前方](http://127.0.0.1:5173/?view=cruise&yaw=25&mode=balanced) · [右侧](http://127.0.0.1:5173/?view=cruise&yaw=90&mode=balanced) · [后视](http://127.0.0.1:5173/?view=cruise&yaw=180&mode=balanced)

飞船以 720,000 km/s 滑行。用方向键转头，保持松开推力键。速度线从实际航向向外展开，向右看时从左向右掠过，向后看时收拢。2027-01-02 在 Mac 上以 1280 × 720 对比四个固定视角。自动测试覆盖滚转、侧推、倒飞、漂移、自动巡航和手动接管。Windows 尚待复测。

## 土星光影与星空

[北极与晨昏线](http://127.0.0.1:5173/?view=saturn-north&mode=balanced) · [转向途中](http://127.0.0.1:5173/?view=saturn-pan&mode=balanced) · [正对太阳](http://127.0.0.1:5173/?view=saturn-sun&mode=balanced) · [南半球环影](http://127.0.0.1:5173/?view=saturn-winter&mode=balanced)

2027-01-02 在 Mac 上以 1280 × 720 对比这四个机位及穿环航线第 3 秒。前三个机位只改变朝向。北极亮边和重复六边纹已去除，云带渐暗，太阳入镜时银河仍可见。全局测光保留环境变化和日食响应。自动测试覆盖 61 个转向角度，曝光和星光系数均不随朝向改变。Windows 尚待复测。

## 巨行星轨道视角

[木星 5 秒](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=jupiter&seconds=5) · [大红斑 12 秒](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=jupiter&seconds=12) · [土星 3 秒](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=saturn&seconds=3) · [天王星 17 秒](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=uranus&seconds=17) · [海王星 6 秒](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=neptune&seconds=6)

2027-01-01，M1、Ego Lite、1280 × 720，均衡贴图、高画质。四条航线各测三个固定机位，按下表秒数顺序记录回调间隔。上轮为全星系材质试验版。每个机位只测一次。

| 航线 | 时间（秒） | 本轮中位数（毫秒） | 上轮 P95（毫秒） | 本轮 P95（毫秒） |
| --- | --- | --- | --- | --- |
| 木星 | 0 / 5 / 12 | 33.3 / 33.4 / 33.3 | 50.0 / 34.4 / 38.3 | 48.8 / 35.3 / 35.3 |
| 土星 | 3 / 16 / 24 | 33.3 / 33.4 / 33.3 | 34.4 / 37.9 / 34.4 | 35.4 / 35.4 / 51.0 |
| 天王星 | 8 / 17 / 24 | 33.3 / 33.4 / 33.3 | 34.4 / 34.4 / 38.6 | 49.3 / 35.3 / 49.3 |
| 海王星 | 0 / 6 / 13 | 33.3 / 33.4 / 33.8 | 34.4 / 39.7 / 34.3 | 50.0 / 49.8 / 49.1 |

新增云纹由 GPU 启动时生成，四颗巨行星共用一张带多级渐远纹理的 1024 × 1024 RGBA8 贴图，约占 5.3 MiB。31 条管线编译通过。四条进近链接均进入飞行，天王星使用轻量模式，其余使用均衡模式。

木星进近链接进入 ready 后，从开始观测到第一次动画回调，上轮测得 744 毫秒，本轮两次为 805 和 866 毫秒。各自 4.1 秒的观测窗口内，后续间隔均小于 100 毫秒。首个间隔包含浏览器测试调度，仍需单独排查，并在 Windows 实机复测冷启动、连续进近和慢帧。

## 全星系材质试验

[地球海面](http://127.0.0.1:5173/tools/flight-bench.html?case=surface&body=earth&height=24&lat=-20&lon=-25) · [陆地](http://127.0.0.1:5173/tools/flight-bench.html?case=surface&body=earth&height=80&lat=10&lon=30) · [云层](http://127.0.0.1:5173/tools/flight-bench.html?case=surface&body=earth&height=4800&lat=-20&lon=-25) · [木卫二](http://127.0.0.1:5173/tools/flight-bench.html?case=surface&body=europa&height=22) · [木星云顶](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=jupiter&seconds=27) · [土星环](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=saturn&seconds=13) · [太阳](http://127.0.0.1:5173/tools/flight-bench.html?case=still&body=sun&seconds=2) · [银河](http://127.0.0.1:5173/tools/flight-bench.html?case=still&view=galaxy)

`case=surface` 使用离地高度（米），地球支持经纬度。`case=still` 可固定太阳或巨行星进近航线的第 0–50 秒。2027-01-01 在 Apple M1、Ego Lite、1280 × 720 均衡高画质下比较了 19 个机位，基线含上轮岩屑。每次预热 30 帧、采样 60 帧。下表为回调间隔，单位毫秒。

| 机位 | 上轮中位数 | 本轮中位数 | 上轮 P95 | 本轮 P95 |
| --- | ---: | ---: | ---: | ---: |
| 月球 12 米 | 82.2 | 71.9 | 92.4 | 82.1 |
| 火星 12 米 | 89.7 | 75.2 | 99.2 | 86.8 |
| 水星 12 米 | 90.9 | 75.8 | 100.5 | 87.3 |
| 地球陆地 80 米 | 81.5 | 72.8 | 91.1 | 83.6 |
| 木卫二 22 米 | 72.0 | 55.4 | 80.0 | 65.6 |
| 土卫二 22 米 | 90.5 | 75.2 | 103.8 | 87.6 |

天王星进近第 17 秒首次 P95 为 151.7 毫秒，三次复测为 48.4、34.3、34.4 毫秒。木星第 5 秒首次 P95 为 48.0 毫秒，两次复测为 50.8、34.3 毫秒。仍需跟踪慢帧。地形高度改用 WebGPU 四点采样，与 225 个双线性插值参考值的归一化最大误差约为 1.14 × 10⁻⁷。

## 岩石地表材质试验

[月球 12 米](http://127.0.0.1:5173/tools/flight-bench.html?case=surface&body=moon&height=12) · [火星 12 米](http://127.0.0.1:5173/tools/flight-bench.html?case=surface&body=mars&height=12) · [水星 12 米](http://127.0.0.1:5173/tools/flight-bench.html?case=surface&body=mercury&height=12) · [月球 120 米](http://127.0.0.1:5173/tools/flight-bench.html?case=surface&body=moon&height=120)

2027-01-01，Apple M1，Ego Lite，均衡贴图、高画质、1280 × 720。相同固定姿态预热 30 帧后测量 60 帧。下表是绘制回调间隔，单位毫秒。各测一次，不能据此判断长期性能。

| 机位 | 原版中位数 | 增强中位数 | 原版 P95 | 增强 P95 |
| --- | ---: | ---: | ---: | ---: |
| 月球 12 米 | 80.9 | 82.6 | 91.9 | 93.3 |
| 火星 12 米 | 83.8 | 87.4 | 98.7 | 99.4 |
| 水星 12 米 | 89.6 | 85.1 | 100.8 | 96.5 |
| 月球 120 米 | 69.3 | 66.4 | 74.9 | 75.9 |

## 2027-01-01 WebGPU 初版

Apple M1、Chrome 无头模式、Metal 硬件适配器。均衡与轻量（关闭 HDR）各通过 14 个目的地，均衡通过九条专用航线。检查了封面启动、贴图切换、窗口缩放、设备断开提示和轻量包零贴图请求。Pages 构建的 29 条管线均可创建。

1280 × 720 均衡高画质固定回放的绘制回调间隔如下，单位毫秒。数据仅代表本机，未在 Windows 上复测。

| 航线 | 中位数 | P95 | 最长 |
| --- | ---: | ---: | ---: |
| 地球穿云 | 16.7 | 23.4 | 28.2 |
| 土星穿环 | 16.7 | 16.8 | 16.8 |
| 木卫二着陆 | 16.7 | 66.6 | 77.2 |
| 木星穿云 | 33.4 | 50.1 | 61.5 |

[逐条创建管线](http://127.0.0.1:5173/tools/flight-bench.html?case=pipelines) 的耗时包含源码加载。WebGPU 记录帧间隔与提交耗时，未启用 GPU 时间戳查询。
