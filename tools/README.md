# 维护纹理

## 生成发布贴图

原始分辨率的游戏素材保存在 `tools/texture-sources/`，浏览器只使用 `textures/preview.webp` 和 `textures/medium/`。高清文件仍在本地保留，不随游戏发布。日常开发和 `pnpm build` 直接使用已有发布贴图。只有更新素材或调整编码质量时才需重新编码，避免反复压缩发布文件。

重建预览和均衡源图使用 ImageMagick。发布编码需要 `avifenc`（本次使用 libavif 1.4.2）、`cwebp` 和 `jpegtran`。在项目根目录执行以下命令。只调整编码参数时可跳过前两行。

```sh
sh tools/build-preview.sh
sh tools/build-medium.sh
sh tools/pack-textures.sh
node --test test/loading.test.js
pnpm build
```

本地高清彩色和反照率图以 AVIF 保存。火星和月球高程从原 JPEG 下半幅按块无损裁出，均衡版使用合并的 JPEG 图集。水星高程在两档均为无损 WebP。共用预览图和其余均衡版图片使用有损 WebP。

用以下命令核对高程。每项差异像素数应为 0。更新素材后，按 `src/resources.js` 中的文件清单分别加上共用的 `textures/preview.webp`，将均衡贴图总量同步到 `src/messages.js` 和说明文档。

```sh
for name in mars moon; do
  magick compare -metric AE "tools/texture-sources/$name.jpg[4096x2048+0+2048]" "textures/$name-dem.jpg" null:
done
for dir in '' 'medium/'; do
  magick compare -metric AE "tools/texture-sources/${dir}mercury-dem.png" "textures/${dir}mercury-dem.webp" null:
done
```

## 水星全球地形

运行游戏无需 ImageMagick。只有需要重建真实地貌数据或预览图时才用到它。`mercury-data.mjs` 将原始通道写入当前工作目录，请在临时目录内运行。

使用 [USGS DEM v2](https://planetarymaps.usgs.gov/mosaic/Mercury_Messenger_USGS_DEM_Global_665m_v2.tif) 和 [USGS MDIS v3](https://planetarymaps.usgs.gov/mosaic/Mercury_MESSENGER_ClrMosaic_global_665m_v3.tif) 的原始 GeoTIFF。脚本直接读取这两个版本的未压缩数据条带。高程原点为东经 0°，颜色原点为西经 180°，两者均从北向南排列。脚本把高程图平移半个周长，统一坐标后按覆盖面积降采样。

在项目根目录执行以下命令，先将 `input` 设为原始数据所在目录。

```sh
input=/path/to/geotiffs
root="$PWD"
work="$(mktemp -d)"
cd "$work" || exit 1
node "$root/tools/mercury-data.mjs" "$input/Mercury_Messenger_USGS_DEM_Global_665m_v2.tif" "$input/Mercury_MESSENGER_ClrMosaic_global_665m_v3.tif"
magick -size 4096x2048 -depth 8 gray:mercury-dem.gray -strip mercury-dem.png
magick -size 4096x2048 -depth 8 rgb:mercury-mdis.rgb -sampling-factor 4:2:0 -quality 91 -strip mercury-mdis.jpg
cd "$root" || exit 1
printf '%s\n' "$work"
```

检查输出后将高程 PNG 和多光谱 JPEG 放入 `tools/texture-sources/`。高程图每级为 40 米，零海拔编码为 136。

## 月球反照率和高程

从 [NASA CGI Moon Kit](https://science.nasa.gov/svs/cgi-moon-kit/) 下载 2019 年的 `lroc_color_poles_4k.tif` 与 `ldem_16_uint.tif`，放在同一目录。两者均以零度经线为中心。使用 16 位量化深度的 ImageMagick，在项目根目录执行以下命令。

```sh
input=/path/to/moon
magick \
  \( "$input/lroc_color_poles_4k.tif" -colorspace Gray -resize 4096x \) \
  \( "$input/ldem_16_uint.tif" -resize 4096x -level 0,42000 \) \
  -append -strip -depth 8 -quality 91 tools/texture-sources/moon.jpg
```

上半幅为反照率，下半幅为高程。原始高程每级为半米，数值 20000 对应参考球面。转为 8 位后，着色器按 `21 × 采样值 − 10` 得到近似千米数。两层共用一个 R8 纹理单元，轻量版生成相同布局，预览图只取反照率。

## 火星维京号影像与高程

下载[亚利桑那州立大学收录的维京号拼接图](https://www.mars.asu.edu/data/mdim_color/)的八块原始 PNG 和 NASA PDS 的 [megt90n000eb.img](https://pds-geosciences.wustl.edu/mgs/mgs-m-mola-5-megdr-l3-v1/mgsl_300x/meg016/megt90n000eb.img)，保留文件名，放到同一个目录。用 16 位量化深度的 ImageMagick 和 Node.js 在项目根目录执行以下命令。

```sh
sh tools/build-mars.sh /path/to/mars-sources
sh tools/build-preview.sh
sh tools/pack-textures.sh
```

脚本按东西经顺序拼合南北两排影像，将 [MOLA 高程网格](https://pds-geosciences.wustl.edu/mgs/mgs-m-mola-5-megdr-l3-v1/mgsl_300x/meg016/megt90n000eb.lbl)平移半个周长，使两层以零度经线为中心。高程为大端有符号整数，单位是米。为保留平原起伏，低于 5 千米的地形占编码区间的前四分之三。着色器的 `marsHeight` 和轻量版的 `martianField` 需同步维护此编码。高清和均衡版共用相同的上下两层布局，分别写入 `tools/texture-sources/mars.jpg` 和 `tools/texture-sources/medium/mars.jpg`。

## 首屏和星图预览

替换高清图后，在项目根目录运行 `sh tools/build-preview.sh`。每格 512 × 256，排列顺序与 `src/resources.js` 的 `maps` 和 `style.css` 的星图图标位置一致。只裁取月球、火星图集的上半部分，给火星缩略图添加红褐色。

## 均衡版和轻量版

高清源图更新后，在项目根目录运行 `sh tools/build-medium.sh`。该命令将两边的分辨率各减半，生成 `tools/texture-sources/medium/` 下与原图同名的文件。水星高程保留为无损 PNG。接着运行发布编码步骤，核对预览图与两档的下载量。

轻量版的 `src/gpu/lite.wgsl` 复用 `src/gpu/sky.wgsl` 中的噪声函数。在离屏帧缓冲中按 `maps` 的顺序生成纹理，无需图像文件。可用 `pnpm build:lite` 生成不含 `textures/` 的压缩包，解压部署后测试星图和水星地表。

## 水星、月球和火星的局部地形

`src/mercury-terrain.js` 在 Web Worker 中用固定随机种子生成撞击坑和岩块。火星只复用岩块，台地和沙丘由 `src/gpu/mars-field.wgsl` 在 GPU 上生成。红、绿通道共同存储 12 位高度，蓝通道存储材质变化。修改生成算法、尺寸或编码时，请同步更新 `src/mercury-worker.js` 中的缓存版本和相应采样测试。无需制作或部署这两张 PNG。
