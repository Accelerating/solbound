# SolBound

一款在桌面浏览器中运行的第一人称太空飞行游戏。从地球出发，巡航至月球、穿越土星环，或在木卫二的冰谷中寻找落点。太阳系内有 14 个目的地，其中 9 个可以着陆。轨道距离和引力效果为飞行体验做了调整。

## 本地试玩

使用 Node.js 24、pnpm 11.21.0 和支持 WebGPU 的桌面浏览器。在项目根目录运行

```sh
pnpm install --frozen-lockfile
pnpm dev --local
```

打开 [SolBound](http://127.0.0.1:5173/)，按 **M** 选择目的地。也可以直接试飞 [朝日升空](http://127.0.0.1:5173/?trial=earth&start=sunward&mode=balanced)、[土星穿环](http://127.0.0.1:5173/?approach=saturn&start=rings&mode=balanced) 或 [木卫二冰谷](http://127.0.0.1:5173/?trial=europa&mode=lite)。

材质试飞　[地球海面](http://127.0.0.1:5173/?trial=earth&lat=-20&lon=-25&mode=balanced) · [月面岩屑](http://127.0.0.1:5173/?surface=moon&mode=balanced) · [土卫二冰原](http://127.0.0.1:5173/?trial=enceladus&mode=balanced) · [木星穿云](http://127.0.0.1:5173/?approach=jupiter&start=entry&mode=balanced) · [太阳](http://127.0.0.1:5173/?approach=sun&mode=balanced) · [固定机位回放](LIGHTING.md#全星系材质试验)

巨行星进近　[木星大红斑](http://127.0.0.1:5173/?approach=jupiter) · [土星环](http://127.0.0.1:5173/?approach=saturn) · [天王星极区](http://127.0.0.1:5173/?approach=uranus) · [海王星暗斑](http://127.0.0.1:5173/?approach=neptune)

游戏仅使用 WebGPU。请开启硬件加速，通过本机地址或 HTTPS 访问。局域网 IP 的普通 HTTP 地址无法使用 WebGPU。运行本地开发服务后可[逐条检查渲染管线](http://127.0.0.1:5173/tools/flight-bench.html?case=pipelines)。

| 按键 | 操作 |
| --- | --- |
| 鼠标 / 方向键 | 环顾，Esc 释放鼠标 |
| W / S、A / D | 前进、后退、左右平移 |
| 左 Shift / F | 起飞或升高、降低 |
| Q / E、Z | 横滚、扶正 |
| 空格 | 长按制动 |
| G / L | 切换自动驾驶、尝试垂直着陆 |

## 测试与发布

| 命令 | 用途 |
| --- | --- |
| `pnpm test` | 运行自动化测试 |
| `pnpm build` | 生成静态站点 `dist/` |
| `pnpm build:zip` | 生成 `solbound.zip`，含均衡和轻量两档 |
| `pnpm build:lite` | 生成 `solbound-lite.zip`，使用程序生成的贴图 |

Cloudflare Pages 使用构建命令 `pnpm build`，输出目录 `dist`，环境变量 `PNPM_VERSION=11.21.0`。Node.js 版本由 `.node-version` 指定。构建需要 `sh`，生成压缩包还需 `zip`。

[开发路线](ROADMAP.md) · [光影与性能测试](LIGHTING.md) · [贴图维护](tools/README.md)

## 纹理署名

火星影像来自亚利桑那州立大学发布的 NASA [Viking Merged Color Mosaic](https://www.mars.asu.edu/data/mdim_color/)，地形来自 NASA 行星数据系统收录的 [Mars Global Surveyor MOLA MEGDR](https://pds-geosciences.wustl.edu/mgs/mgs-m-mola-5-megdr-l3-v1/mgsl_300x/meg016/)。游戏对它们做了拼接、经度对齐、灰度转换、降采样和压缩，并在渲染时重新着色。

水星影像和高程来自 MESSENGER 任务及 USGS Astrogeology 的[全球数字高程模型](https://astrogeology.usgs.gov/search/map/mercury_messenger_global_dem_665m)和 [MDIS 多光谱全球镶嵌图](https://astrogeology.usgs.gov/search/map/mercury_messenger_mdis_global_color_mosaic_665m)。游戏对原始数据做了坐标对齐、降采样和压缩。

月球反照率和激光测高数据来自 [NASA Goddard Scientific Visualization Studio 的 CGI Moon Kit](https://science.nasa.gov/svs/cgi-moon-kit/)（Ernie Wright，LRO / LROC、LOLA 团队）。游戏将 2019 年月球颜色图转为灰度，并与缩放、量化的高程图合并压缩。

行星、地球昼夜与云层、银河底图来自 [Solar System Scope / INOVE](https://www.solarsystemscope.com/textures/)，使用 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 许可。部分文件经过缩放、压缩和重命名，运行时还会着色、混合及叠加程序化细节。海王星、太阳、土星环、近地地形和附加星场由程序生成。
