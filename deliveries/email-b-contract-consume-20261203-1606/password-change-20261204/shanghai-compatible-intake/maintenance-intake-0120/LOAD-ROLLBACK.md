# 上海原bundle精确五前像最小delta（未初装）

原B/c30f，源码父提交293e9bf7263080d6e750425cb47c01ccbf529851；目标是Owner上海五件SHA固定bundle，不把英国Git树或5f57短号当整仓commit。
前像取件：原本域launcher-runtime-consume-20261204/support775/customer-center/scripts三件，实际sha256sum核core=d51ca10c42572abaf9dd5ba5c09408947aaa79012ac47afab9219c55af7aa6cf、http=6b252f8b576547f32aa1808c0db1d1ffb59898453b03c0fe8357c070c86ccc9f、mail=5f57d1ec4ebdef6bf0f6ad19b01276693ae056b5beeed5e0f7a21c4996c1943b，与Owner同bundle pins一致。UI取原8d21 Git blobs，前像SHA也逐件一致。未请求/读取秘密，未探异机临时目录。

## 最小差异
against-shanghai.patch只有5目标：core新增原293e9bf change_password函数；http新增该路由和LOGIN_ONLY单项allowlist；UI两件复用原293e9bf已验差异；mail逐字应用原上海DirectMail patch8ab8d4299d928d4b6ccc1f7b255d185f87951c5eb82a5d5517dfc7bf5d08ec53。core其余方法AST完全相同；http撤掉新增块/token后逐字等于实际前像。保上海geo/ecosystem/twin处理、可选扩展参数、challenge(token=...)、原加密/身份/权限逻辑，不搬英国不同版本。boot.py/ops.py/deploy模板KEEP，原0400 launcher未动，绝不拿候选五件全量覆盖未知前像。

## 必要差异测试
新tests/test_shanghai_password_compat_delta.py只跑2项exit0，原7测复用不重跑。
1 核core既有方法AST/HTTP既有全字节保留；候选core/http/mail实际__file__均在此候选；DirectMail原provider/465端点消费常量在位。
2 上海真实Center/SQLite和真实HTTP parser/handler用内存请求完成change_password，旧session拒、新密码可登录、无新增outbox；同handler原ecosystem路由仍调用原扩展接口（业务adapter用观察替身，不冒生态全流程）。
依赖是原同support775真实模块+已有vendor46.0.3，无类型桩/安装/venv/真实认证/网络监听/发信。本轮没有复测DirectMail模拟发送或真邮件；浏览器/真实服务/42.0.8锁环境仍未验。UI两件字节与原293e9bf相同，复用aa281 Node解析exit0回执。

## 原aa281首次安装合同
目标根按Owner：/var/lib/email-crm-installation-d38cbb2c-20261130-0105/customer-center；CUSTOMER_MANIFEST.json应核SHA31fcf3ef534b8f9ca0771566b6aaa8e01cabd272409ee151e01f8b2490a5710b。服务模板沿原deploy/pr122-customer-center/xuanjun-customer-center.service；正式boot/venv/unit/socket及账号此前不存在，本件是初装准备，不是restart、无新生产监听授权。原维护链负责身份、保护runtime/assets/socket/UID映射与合法初装，不占TC、不建第二服务。本席没有初装operation号。
安装前按INSTALL-MANIFEST五件before逐件比对，保存原前像/实际缺失状态和恢复点；使用against-shanghai.patch先check再沿原维护入口应用，逐件核after。若已有after则不重叠应用；未知SHA交实际diff，不能用包内完整候选覆盖。保boot/ops及所有未列路径、DB/WAL/outbox/旧回执/未知WIP。包内完整候选用于读回比对，不是覆盖授权。
磁盘5件after -> 原合法首次服务启动与实际加载版本 -> 原授权账号改密与会话读回三段分列。配置在磁盘不等服务在运行，customer-api socket尚未实证注册；真实密码/验证码仅保护域，邮件已验收不再重发。
回退仅恢复五件真实前像；首次安装unit/socket/身份由原维护按实际初装记录恢复，不猜不存在项可删，不删历史DB或重投。密码/会话撤销是业务外效，代码回退不复原旧密码/会话；必要恢复沿原找回流程。
