# 原719小验离线依赖：公开原轮包，不含私有site

此件只补环境，原组合树包336bc804…、manifest ad00dd94…及原719/97352历史不变。安维不代跑接收方导入或测试。

## 来源与分发
三包来自06:04原获准隔离依赖修复公开files.pythonhosted.org发行资产；WHEEL-SOURCES.json含原安装报告引用、公开URL、精确wheel SHA、缓存来源、标签及许可成员。本轮仅从已有下载/原pip CacheControl response.body按精确SHA回收，无网络/新源/系统安装，没有复制已安装私有deps/venv。
cryptography42.0.8为Apache-2.0/BSD任选许可；cffi2.0.0为MIT-0；pycparser2.23为BSD。完整原wheel中全部版权/许可/notice保留，不修改wheel、不移除条款。本次授权范围仅向原小验交非秘密可再分发公开离线依赖，许可不等业务授权。

## 版本/ABI
Python要求CPython3.11，Linux x86_64，SOABI cpython-311-x86_64-linux-gnu；源成功3.11.13，目标本人已报3.11.13。cryptography wheel cp39-abi3（CPython3.11兼容）manylinux_2_28，需glibc>=2.28；cffi wheel cp311-cp311/manylinux_2_17或2014；pycparser py3-none-any。实际版本crypto42.0.8/cffi2.0.0/pycparser2.23，不用默认Python3.6/crypto3.2.1替代，不强导跨ABI。

## 接收顺序（小验本人执行）
1. 本人核外包SHA/独立MANIFEST SHA、tar成员及每件size/SHA，先签收。MANIFEST.json不自包含；tar期望集合=manifest.files键+MANIFEST.json，先验外部manifest完整SHA，再逐件核。
2. 仅用本岗原合法入口解压到工作区新隔离目录，不改挂载/ACL。不得全局pip或覆盖已有site、锁、系统Python。
3. 同ABI解释器已具pip时可用：PY -m pip install --no-index --no-deps --require-hashes --find-links ./wheels --target ./new-isolated-site -r offline-requirements.txt。target必须新建且位于本人隔离工作区，不加--upgrade。
4. 如该Python没有pip，可用同包纯标准库install-offline.py：在本次解包隔离目录执行 PY -B install-offline.py --target ./new-isolated-site。脚本核ABI/glibc/三wheel SHA，保留所有wheel成员/许可证，只写cwd中新target；不取网、不导入payload、不写系统site。该脚本仅做wheel展开，未运行小验代码。任一步拒绝/不符即停回原错，不借其它venv。
5. 本人用PYTHONPATH=该新site，以同解释器真实import cryptography/_cffi_backend/pycparser，记录版本、ABI、模块来源SHA与exit；先通过本人才在原719记录按原三命令复跑。不要把本交件/安维源端历史import代本人import，也不把替身Provider当正式Agent。

原安装器无须pip联网启动器，未携带pip或其它来源。原三命令代码包不重包/重投；本轮无live/正式DB/旧FAILED/账号/外部业务动作。接收端hash/import/复测均待本人回执。
