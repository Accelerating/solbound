# 光影与性能验证

## 本机回放

运行 `pnpm dev --local`，保持测试页在前台，每次只打开一条航线。

- [14 个目的地](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys) · [轻量版关闭 HDR](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&mode=lite&hdr=0) · [九条专用航线](http://127.0.0.1:5173/tools/flight-bench.html?case=journeys&passes=1)
- 固定回放链接可加 `&startup=1` 单测首帧，或加 `&diagnose=1` 排查慢帧。

## 2027-01-01 实测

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
