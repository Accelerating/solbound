# 光影与性能验证

## 本机回放

运行 `pnpm dev --local`，保持测试页在前台，每次只打开一条航线。

- [14 个目的地](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys) · [轻量版关闭 HDR](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&mode=lite&hdr=0) · [九条专用航线](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&passes=1)
- 固定回放链接可加 `&startup=1` 单测首帧，或加 `&diagnose=1` 排查慢帧。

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

`case=surface` 使用离地高度（米），地球支持经纬度。`case=still` 可固定太阳或巨行星进近航线的第 0–45 秒。2027-01-01 在 Apple M1、Ego Lite、1280 × 720 均衡高画质下比较了 19 个机位，基线含上轮岩屑。每次预热 30 帧、采样 60 帧。下表为回调间隔，单位毫秒。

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
