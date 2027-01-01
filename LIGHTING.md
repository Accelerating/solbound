# 光影与性能验证

## 本机回放

运行 `pnpm dev --local`，保持测试页在前台，每次只打开一条航线。

- [14 个目的地](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys) · [轻量版关闭 HDR](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&mode=lite&hdr=0) · [九条专用航线](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&passes=1)
- 固定回放链接可加 `&startup=1` 单测首帧，或加 `&diagnose=1` 排查慢帧。

## 2027-01-01 WebGPU

Apple M1、Chrome 无头模式、Metal 硬件适配器。均衡与轻量（关闭 HDR）各通过 14 个目的地，均衡通过九条专用航线。检查了封面启动、贴图切换、窗口缩放、设备断开提示和轻量包零贴图请求。Pages 构建的 29 条管线均可创建。

1280 × 720 均衡高画质固定回放的绘制回调间隔如下，单位毫秒。数据仅代表本机，未在 Windows 上复测。

| 航线 | 中位数 | P95 | 最长 |
| --- | ---: | ---: | ---: |
| 地球穿云 | 16.7 | 23.4 | 28.2 |
| 土星穿环 | 16.7 | 16.8 | 16.8 |
| 木卫二着陆 | 16.7 | 66.6 | 77.2 |
| 木星穿云 | 33.4 | 50.1 | 61.5 |

[逐条创建管线](http://127.0.0.1:5173/tools/flight-bench.html?case=pipelines) 的耗时包含源码加载。回放可用 `renderer=webgpu` 或 `renderer=webgl` 固定后端。WebGPU 记录帧间隔与提交耗时，未启用 GPU 时间戳查询。

## 2027-01-01 WebGL 2 基线

Apple M1、Chrome、1280 × 720、均衡贴图、高画质。下表为绘制回调间隔，单位毫秒。

| 固定回放 | 中位数 | P95 | 最长 |
| --- | ---: | ---: | ---: |
| [地球穿云](http://127.0.0.1:5173/tools/flight-bench.html?case=earth&gpu=0) | 22.9 | 33.4 | 36.3 |
| [土星穿环](http://127.0.0.1:5173/tools/flight-bench.html?case=saturn&gpu=0) | 16.5 | 18.5 | 18.8 |
| [木卫二着陆](http://127.0.0.1:5173/tools/flight-bench.html?case=europa&gpu=0) | 33.0 | 103.0 | 125.7 |
| [冰谷转头](http://127.0.0.1:5173/tools/flight-bench.html?case=turn&gpu=0) | 57.9 | 67.5 | 109.1 |
| [木星穿云](http://127.0.0.1:5173/tools/flight-bench.html?case=survey&body=jupiter&clouds=1&gpu=0) | 50.9 | 94.3 | 110.6 |

提前检查泛光缓冲区后，首次编译对照中主线程提交从 5.67 秒降至 20 毫秒，显卡仍需约 5.49 秒。木星曾出现的秒级停顿未复现，原因待查。

普通和专用航线以 60 Hz 推进物理，640 × 360 抽帧检查飞行阶段与 WebGL 错误，全部通过。跨显卡和公网验证见[开发路线](ROADMAP.md)。
