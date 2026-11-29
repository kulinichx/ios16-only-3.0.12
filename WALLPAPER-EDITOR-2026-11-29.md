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
- 初版未改动应用 entitlements。真机失败反馈后的修订新增 `com.apple.springboard.opensensitiveurl`，仅用于当前固定的照片原图跳转；不改动底层越狱功能，并在打包校验中检查该签名权限。

## 原图定位依据与限制

参考 iOS 16.5 PhotosUIPrivate 中 `-[PUWallpaperPosterEditorController _showPhotoInLibrary]` 的实际实现：从照片标识取得 UUID，构造 `photos://contentmode?id=photos&assetuuid=%@&oneUp=1`，经 `LSApplicationWorkspace` 的 `openSensitiveURL:withOptions:error:` 打开，传入 FrontBoard 的 UnlockDevice 和 PromptUnlockDevice 选项。

研究二进制：`https://raw.githubusercontent.com/donato-fiore/iOS-Runtime-Headers/main/16.5/PrivateFrameworks/PhotosUIPrivate.framework/PhotosUIPrivate`

SHA-256：`13EB204ADF5A6A6DC6B082E70AB48ED26468E1E533C433A873C920D8A2025186`。

运行时防御性解析私有类、方法和选项符号；不可用时提示失败，不用仅打开照片首页冒充定位成功。该路径是系统私有实现，不等于稳定公开 API，越狱也不保证所有版本/启动状态均可用。返回打开成功不能证明照片已准确定位，仍需用户的 iOS 16 真机验证。

## 验证范围

本地源码契约、裁剪几何和持久化测试；macOS 构建中补充 Foundation 原生测试，以替身验证定位 URL、选项及失败分支，不实际启动照片 App。

真机验收：检查全屏构图与保存后首页一致；捏合、拖动、轻点切换；取消/完成；更换照片后取消选图；重置后取消编辑；图库定位后返回；旧壁纸及原图删除状态。视频与 Live Photo 需回归原有导入行为。

## 真机反馈修订

- 底部不再复用顶部的深色材质按钮。左下使用透明背景白色照片图标，右下使用深色圆点配白色圆形的系统符号；44pt 点击区域保持不变，不随深浅主题切换颜色。
- 原图跳转失败的根因尚不能仅凭截图确定。已发现并补充签名缺失的 sensitive-URL 权限，同时将类加载回退改为 iOS 的 MobileCoreServices 路径。
- `com.apple.springboard.opensensitiveurl` 与 `launchapplications` 是两个独立签名项；参考 Cydia 的公开签名配置：`https://github.com/sbingner/cydia/blob/master/entitlements.xml`。
- 失败时提供仅含错误域和错误码的诊断，不显示照片 UUID、URL 或错误 userInfo。`PhotoNavigation` 代码 1/2/3/4/5/6 分别表示原图标识或可见性、框架、选项符号、类工厂、打开方法、无系统错误详情的打开失败。系统返回的错误保留原域和代码。
- 权限补齐不等于真机跳转已验证。需安装新包后复测，如仍失败可按诊断码继续定位。
- 比例修订：按用户的苹果参考截图，将底部符号字号从 30pt 调整为 20pt；顶部改为 14pt 半粗文字、28pt 可见胶囊高度，四角仍保留至少 44pt 点击区域。顶部控制行的透明点击区域最多越过安全区顶边 8pt，恰好抵消胶囊背景的 8pt 内缩：可见胶囊不进入状态栏安全区，减少遮挡 Dopamine 标题；低安全区设备额外保留距屏幕顶端 28pt 的点击区域下限。首页和壁纸预览坐标不变。此轮不修改图库跳转和保存逻辑。
