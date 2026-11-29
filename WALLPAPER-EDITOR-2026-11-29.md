# 壁纸编辑更新说明（2026-11-29）

## 可用于发布的功能说明

壁纸编辑升级为全屏预览。拖动照片调整位置，双指捏合调整大小；轻点照片可在首页效果与纯壁纸之间切换。顶部“取消”放弃本次调整，“完成”保存壁纸及构图。左下角可更换壁纸，右下角菜单提供“在图库中显示照片”和“重置构图”。

此前保存的壁纸没有关联原照片信息，需要重新选择并保存一次，才能使用图库定位。图库中的原照片被删除后，已保存的壁纸不受影响。

编辑页面不额外显示“效果预览”“仅壁纸”等模式提示；轻点切换的用法只在更新说明中介绍。保留 VoiceOver 切换预览操作。

## 实现范围

- 复用真实首页视图、壁纸裁剪、背景模糊和自适应遮罩算法。预览首页不启动越狱操作、入口动画、更新检查或温度定时器。
- 静态照片更换和重置均先保留在编辑草稿中，仅“完成”提交；取消选图或载入失败不会替换当前草稿。
- 沿用视频和 Live Photo 原有的直接导入流程，不扩展动态壁纸编辑功能。
- 原照片的 PhotoKit local identifier 与壁纸文件名一起保存。旧壁纸、无有效标识的照片禁用图库定位；有完整照片权限时额外检查原照片是否存在，不主动请求扩大照片权限。
- 未改动应用 entitlements，也未改动底层越狱功能。

## 原图定位依据与限制

参考 iOS 16.5 PhotosUIPrivate 中 `-[PUWallpaperPosterEditorController _showPhotoInLibrary]` 的实际实现：从照片标识取得 UUID，构造 `photos://contentmode?id=photos&assetuuid=%@&oneUp=1`，经 `LSApplicationWorkspace` 的 `openSensitiveURL:withOptions:error:` 打开，传入 FrontBoard 的 UnlockDevice 和 PromptUnlockDevice 选项。

研究二进制：`https://raw.githubusercontent.com/donato-fiore/iOS-Runtime-Headers/main/16.5/PrivateFrameworks/PhotosUIPrivate.framework/PhotosUIPrivate`

SHA-256：`13EB204ADF5A6A6DC6B082E70AB48ED26468E1E533C433A873C920D8A2025186`。

运行时防御性解析私有类、方法和选项符号；不可用时提示失败，不用仅打开照片首页冒充定位成功。该路径是系统私有实现，不等于稳定公开 API，越狱也不保证所有版本/启动状态均可用。返回打开成功不能证明照片已准确定位，仍需用户的 iOS 16 真机验证。

## 验证范围

本地源码契约、裁剪几何和持久化测试；macOS 构建中补充 Foundation 原生测试，以替身验证定位 URL、选项及失败分支，不实际启动照片 App。

真机验收：检查全屏构图与保存后首页一致；捏合、拖动、轻点切换；取消/完成；更换照片后取消选图；重置后取消编辑；图库定位后返回；旧壁纸及原图删除状态。视频与 Live Photo 需回归原有导入行为。
