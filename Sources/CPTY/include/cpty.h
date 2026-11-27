#ifndef CPTY_H
#define CPTY_H

#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Spawns an executable attached to a new POSIX pseudo-terminal.
/// Returns child PID on success, or -1 on error (with errno preserved).
pid_t cpty_spawn(
    const char *executable,
    char *const argv[],
    char *const envp[],
    unsigned short rows,
    unsigned short cols,
    int *master_fd_out
);

/// Updates the pseudo-terminal window size. Returns 0 on success, -1 on error.
int cpty_resize(int master_fd, unsigned short rows, unsigned short cols);

/// Non-blocking wait check.
/// Returns 0 if still running, 1 if exited (exit_code_out populated), or -1 on error.
int cpty_poll_exit(pid_t pid, int *exit_code_out);

/// Sends SIGHUP then SIGTERM to terminate the child process group and process.
void cpty_terminate(pid_t pid);

#ifdef __cplusplus
}
#endif

#endif
