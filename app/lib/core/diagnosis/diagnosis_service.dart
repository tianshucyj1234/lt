/// 本地报错诊断知识（确定性规则，不依赖模型）
class DiagnosisHit {
  final String title;
  final String steps;

  const DiagnosisHit(this.title, this.steps);
}

class DiagnosisService {
  DiagnosisService._();

  static const List<List<String>> _rules = [
    [
      r'nullpointer|null pointer|空指针|nil|null',
      '空指针 / 空引用',
      '1. 先定位到报错那一行，看是哪个对象为空；2. 检查是否还没初始化就使用（异步回调里最常见）；3. 加空值判断或提前 return；4. 确认接口返回的字段确实存在。',
    ],
    [
      r'permission denied|权限被拒绝|eacces|access denied|permiso',
      '权限不足',
      '1. 确认 App 是否声明并申请了该权限；2. 到系统设置检查是否被拒绝；3. 若已拒绝，引导重新授权；4. 只申请最小必要权限。',
    ],
    [
      r'timeout|timed out|超时|socketexception|failed host lookup|连接失败|连接超时',
      '网络 / 超时',
      '1. 检查网络与代理；2. 换一个网络试试；3. 增加超时并重试；4. 确认服务地址是否正确。',
    ],
    [
      r'out of memory|outofmemory|内存不足|oom',
      '内存不足',
      '1. 检查是否有大图 / 大列表未释放；2. 限制一次加载的数量；3. 用分页 / 懒加载；4. 降低并发。',
    ],
    [
      r'build failed|gradle|编译失败|compile error|compilation failed',
      '构建失败',
      '1. 先看第一条报错，而不是最后一条；2. 确认依赖版本与编译 SDK；3. 清缓存后重新构建；4. 逐项关闭新加依赖排查。',
    ],
    [
      r'file not found|找不到文件|enoent|no such file',
      '找不到文件',
      '1. 确认路径是否存在；2. 检查相对路径的基准；3. 权限是否覆盖该目录；4. 加存在性判断。',
    ],
    [
      r'database is locked|database locked|数据库锁',
      '数据库被锁',
      '1. 检查是否有未提交事务；2. 开启 WAL 模式；3. 缩短事务时间；4. 避免多线程同时写。',
    ],
    [
      r'unsupported|不兼容|版本过低|requires sdk|版本不匹配',
      '版本不兼容',
      '1. 确认运行环境版本；2. 确认依赖声明范围；3. 升级 / 降级到匹配版本；4. 查官方更新日志。',
    ],
    [
      r'exception|error|崩溃|crash|stack trace|错误',
      '出现异常',
      '1. 记录完整堆栈与复现步骤；2. 定位最先出现的错误；3. 检查最近一次改动；4. 无法定位时先回退上一版。',
    ],
  ];

  static DiagnosisHit? diagnose(String text) {
    if (text.trim().isEmpty) return null;
    for (final r in _rules) {
      try {
        if (RegExp(r[0], caseSensitive: false).hasMatch(text)) {
          return DiagnosisHit(r[1], r[2]);
        }
      } catch (_) {}
    }
    return null;
  }
}
