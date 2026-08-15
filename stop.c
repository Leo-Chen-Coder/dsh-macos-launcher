/* DSH Stop 入口：Mach-O 二进制形式被 macOS 双击启动（脚本可执行文件会被
   LaunchServices 静默拒绝），转交给 dsh-stop.sh。 */
#include <unistd.h>
#include <stdlib.h>
#include <libgen.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <stdio.h>

static int workspace_script(char *out, size_t size, const char *name) {
    char executable[PATH_MAX];
    uint32_t executable_size = sizeof(executable);
    if (_NSGetExecutablePath(executable, &executable_size) != 0) return -1;

    char resolved[PATH_MAX];
    if (realpath(executable, resolved) == NULL) return -1;

    char path[PATH_MAX];
    snprintf(path, sizeof(path), "%s", resolved);
    char *directory = dirname(path); /* MacOS */
    directory = dirname(directory);  /* Contents */
    directory = dirname(directory);  /* DSH Stop.app */
    directory = dirname(directory);  /* repository root */
    return snprintf(out, size, "%s/%s", directory, name) >= (int)size ? -1 : 0;
}

int main(void) {
    char script[PATH_MAX];
    if (workspace_script(script, sizeof(script), "dsh-stop.sh") != 0) return 126;
    setenv("PATH", "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin", 1);
    execl("/bin/bash", "bash", script, (char *)NULL);
    return 127;
}
