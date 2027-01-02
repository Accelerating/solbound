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
| 左 Shift | 自由飞行时沿画面上方推进，落地后垂直起飞，低空模式下垂直上升 |
| F | 降低 |
| Q / E、Z | 横滚、扶正 |
| 空格 | 长按制动 |
| M | 打开星图导航 |
| G / L | 切换自动驾驶、尝试垂直着陆 |

在[地球轨道](http://127.0.0.1:5173/?mode=balanced)按住左 Shift，再用 Q 或 E 横滚，推力会跟着画面上方转动。接管自动下降时也一样。靠近天体时，空格 + 左 Shift 可制动并沿当地竖直方向拉升。在[月面](http://127.0.0.1:5173/?surface=moon&mode=balanced)起飞后，低空模式一直保持垂直升降，升至 2 千米后切回自由飞行。

## 木卫一火山试飞

从[左侧火山](http://127.0.0.1:5173/?orbit=io&lat=-2.73116&lon=-132.75369&mode=balanced)或[右侧火山](http://127.0.0.1:5173/?orbit=io&lat=3.16491&lon=-122.8686&mode=balanced)开始，保持准星不动，按 G 选址着陆。下降时可以转头看坑壁。接近盆底后，火山口会大到超出视野，低头能看到暗色岩壳和发光裂缝。

[飞近火山](http://127.0.0.1:5173/?approach=io&start=entry&mode=balanced)通往另一座较小的火山。向左下方看坑缘缺口，着陆后沿熔岩向上找喷发口。[固定机位与实测](LIGHTING.md#木卫一火山)

## 星图导航

进入[本机试玩](http://127.0.0.1:5173/?mode=balanced)后按 M，选择目的地并「锁定目标」自行驾驶，或选择「自动巡航」从当前位置飞过去。地球和木星始终提供「穿越日食」。

「设置」里的「星图快捷航线」默认关闭。开启后，太阳、四颗巨行星和四颗外行星卫星会显示直达航线的按钮。浏览器会记住这个选择。下方试飞链接和坠亡后的重试不受开关影响。

## 致命进近试飞

开启快捷航线后可在太阳的星图详情中选择「掠过光球」，或直接打开[完整航线](http://127.0.0.1:5173/?approach=sun&mode=balanced)、[日珥前掠飞](http://127.0.0.1:5173/?approach=sun&start=skim&mode=balanced)、[高速直冲](http://127.0.0.1:5173/?trial=sun&start=direct&mode=lite)。掠飞时试着回头看日珥，转头不会改变航线。手动接管后，进入光球时的速度和方向会影响熔毁时间。

木星可从[完整航线](http://127.0.0.1:5173/?approach=jupiter&mode=balanced)或[大红斑云顶前](http://127.0.0.1:5173/?approach=jupiter&start=abyss&mode=balanced)开始。先看近处的云沿滑出视野，再看对岸云墙。失控后可以转头追踪闪电，最后一轮余光消失后还能听见舱框受压。完整航线共 49.60 秒，云顶前的入口还剩 26.60 秒。[固定机位与验证结果](LIGHTING.md#木星大红斑)

土星可从[完整穿环](http://127.0.0.1:5173/?approach=saturn&mode=balanced)、[穿环前](http://127.0.0.1:5173/?approach=saturn&start=rings&mode=balanced)或[金色云海前](http://127.0.0.1:5173/?approach=saturn&start=loss&mode=balanced)开始。第一次保持前视，左舷发动机脱落后，主船从右侧翻滚到光环前。跟着船体向左看，云中最后消失的是红色航行灯。完整航线约 60.22 秒，云海前入口还剩约 18.22 秒。[分离回放与验证](LIGHTING.md#土星云顶分离)

天王星可从[完整航线](http://127.0.0.1:5173/?approach=uranus&mode=balanced)、[竖直暗环前](http://127.0.0.1:5173/?approach=uranus&start=rings&mode=balanced)、[极冠上空](http://127.0.0.1:5173/?approach=uranus&start=entry&mode=balanced)或[最后一道云带前](http://127.0.0.1:5173/?approach=uranus&start=loss&mode=balanced)开始。先保持前视，看右上方的太阳和云带之间闪动的冰晶。温控失效后试着转头，霜枝会沿窗框生长。仪表熄灭后还有约三秒，顶部支撑才开始塌落。完整航线约 55.10 秒，云带前入口还剩约 18.85 秒。[固定机位与验证](LIGHTING.md#天王星极冠)

海王星可从[完整航线](http://127.0.0.1:5173/?approach=neptune&mode=balanced)、[暗斑上空](http://127.0.0.1:5173/?approach=neptune&start=storm&mode=balanced)、[急流前](http://127.0.0.1:5173/?approach=neptune&start=entry&mode=balanced)或[云顶前](http://127.0.0.1:5173/?approach=neptune&start=loss&mode=lite&hdr=0)开始。先看左侧的深蓝暗斑与右侧的银白云峰。失控后留意右舷的两处撞痕，第三次撞击会让裂纹连起来，约 2.82 秒后破窗。完整航线约 45.10 秒，急流前入口还剩约 23.10 秒。[固定机位与实测](LIGHTING.md#海王星暗斑)

下表各入口从推力开始衰减时进入。第一遍不碰动力键，失控后用鼠标或方向键环顾。第二遍在刚进入时按住左 Shift 和空格，尝试脱离。

| 试飞入口 | 入口至失控 | 失控至坠亡 |
| --- | ---: | ---: |
| [太阳](http://127.0.0.1:5173/?approach=sun&start=loss&mode=balanced) | 14.48 秒 | 10.80 秒 |
| [木星](http://127.0.0.1:5173/?approach=jupiter&start=loss&mode=balanced) | 8.02 秒 | 18.00 秒 |
| [土星](http://127.0.0.1:5173/?approach=saturn&start=loss&mode=balanced) | 5.62 秒 | 12.6 秒 |
| [天王星](http://127.0.0.1:5173/?approach=uranus&start=loss&mode=balanced) | 6.25 秒 | 12.6 秒 |
| [海王星](http://127.0.0.1:5173/?approach=neptune&start=loss&mode=balanced) | 6.28 秒 | 12.6 秒 |

表中为开启辅助、无操作时以 60 Hz 步进测得的模拟时间，不含坠亡后等待飞行记录仪出现的时间。失控前的可脱离时机随操作而变。

同样条件下，太阳从完整航线开始到坠亡共 44.40 秒，高速直冲共 12.47 秒。另可对照[自由直落](http://127.0.0.1:5173/?trial=sun&mode=balanced)和[高速斜入](http://127.0.0.1:5173/?trial=sun&start=dive&mode=balanced)。[固定机位与验证结果](LIGHTING.md#太阳掠飞)

## 测试与发布

| 命令 | 用途 |
| --- | --- |
| `pnpm test` | 运行自动化测试 |
| `pnpm build` | 生成静态站点 `dist/` |
| `pnpm build:zip` | 生成 `solbound.zip`，含均衡和轻量两档 |
| `pnpm build:lite` | 生成 `solbound-lite.zip`，使用程序生成的贴图 |

Cloudflare Pages 使用构建命令 `pnpm build`，输出目录 `dist`，环境变量 `PNPM_VERSION=11.21.0`。Node.js 版本由 `.node-version` 指定。构建需要 `sh`，生成压缩包还需 `zip`。

Pages 首页使用 `Cache-Control: no-store`。脚本、着色器、Worker、样式和贴图一起放在 `assets/<内容摘要>/`，同一版本的资源可以长期缓存。发布完成后重新打开[海王星急流](https://solbound.xxzou.com/?approach=neptune&start=entry&mode=balanced)或普通刷新即可加载新版。已打开的游戏不会在飞行中自动切换。自定义域名若有额外的缓存规则，请确保首页遵循源站响应头。开发服务器与 ZIP 的目录结构保持不变。

[开发路线](ROADMAP.md) · [光影与性能测试](LIGHTING.md) · [贴图维护](tools/README.md)

## 纹理署名

火星影像来自亚利桑那州立大学发布的 NASA [Viking Merged Color Mosaic](https://www.mars.asu.edu/data/mdim_color/)，地形来自 NASA 行星数据系统收录的 [Mars Global Surveyor MOLA MEGDR](https://pds-geosciences.wustl.edu/mgs/mgs-m-mola-5-megdr-l3-v1/mgsl_300x/meg016/)。游戏对它们做了拼接、经度对齐、灰度转换、降采样和压缩，并在渲染时重新着色。

水星影像和高程来自 MESSENGER 任务及 USGS Astrogeology 的[全球数字高程模型](https://astrogeology.usgs.gov/search/map/mercury_messenger_global_dem_665m)和 [MDIS 多光谱全球镶嵌图](https://astrogeology.usgs.gov/search/map/mercury_messenger_mdis_global_color_mosaic_665m)。游戏对原始数据做了坐标对齐、降采样和压缩。

月球反照率和激光测高数据来自 [NASA Goddard Scientific Visualization Studio 的 CGI Moon Kit](https://science.nasa.gov/svs/cgi-moon-kit/)（Ernie Wright，LRO / LROC、LOLA 团队）。游戏将 2019 年月球颜色图转为灰度，并与缩放、量化的高程图合并压缩。

行星、地球昼夜与云层、银河底图来自 [Solar System Scope / INOVE](https://www.solarsystemscope.com/textures/)，使用 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 许可。部分文件经过缩放、压缩和重命名，运行时还会着色、混合及叠加程序化细节。海王星、太阳、土星环、近地地形和附加星场由程序生成。
