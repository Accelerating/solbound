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

[逐条创建管线](http://127.0.0.1:5173/tools/flight-bench.html?case=pipelines) 的耗时包含源码加载。WebGPU 记录帧间隔与提交耗时，未启用 GPU 时间戳查询。
