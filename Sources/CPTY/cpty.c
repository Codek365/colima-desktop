#include "cpty.h"

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <unistd.h>
#include <util.h>

pid_t cpty_spawn(
    const char *executable,
    char *const argv[],
    char *const envp[],
    unsigned short rows,
    unsigned short cols,
    int *master_fd_out
) {
    if (executable == NULL || argv == NULL || master_fd_out == NULL) {
        errno = EINVAL;
        return -1;
    }

    struct winsize ws;
    ws.ws_row = rows > 0 ? rows : 24;
    ws.ws_col = cols > 0 ? cols : 80;
    ws.ws_xpixel = 0;
    ws.ws_ypixel = 0;

    int master_fd = -1;
    pid_t pid = forkpty(&master_fd, NULL, NULL, &ws);
    if (pid < 0) {
        return -1;
    }

    if (pid == 0) {
        setenv("TERM", "xterm-256color", 1);
        if (envp != NULL) {
            execve(executable, argv, envp);
        } else {
            execv(executable, argv);
        }
        _exit(127);
    }

    int flags = fcntl(master_fd, F_GETFD);
    if (flags >= 0) {
        fcntl(master_fd, F_SETFD, flags | FD_CLOEXEC);
    }

    *master_fd_out = master_fd;
    return pid;
}

int cpty_resize(int master_fd, unsigned short rows, unsigned short cols) {
    if (master_fd < 0) {
        errno = EBADF;
        return -1;
    }
    struct winsize ws;
    ws.ws_row = rows > 0 ? rows : 24;
    ws.ws_col = cols > 0 ? cols : 80;
    ws.ws_xpixel = 0;
    ws.ws_ypixel = 0;
    return ioctl(master_fd, TIOCSWINSZ, &ws);
}

int cpty_poll_exit(pid_t pid, int *exit_code_out) {
    if (pid <= 0) {
        errno = EINVAL;
        return -1;
    }
    int status = 0;
    pid_t result = waitpid(pid, &status, WNOHANG);
    if (result == 0) {
        return 0;
    }
    if (result < 0) {
        return -1;
    }
    if (exit_code_out != NULL) {
        if (WIFEXITED(status)) {
            *exit_code_out = WEXITSTATUS(status);
        } else if (WIFSIGNALED(status)) {
            *exit_code_out = 128 + WTERMSIG(status);
        } else {
            *exit_code_out = 1;
        }
    }
    return 1;
}

void cpty_terminate(pid_t pid) {
    if (pid <= 0) {
        return;
    }
    kill(-pid, SIGHUP);
    kill(pid, SIGHUP);
    kill(-pid, SIGTERM);
    kill(pid, SIGTERM);
}
