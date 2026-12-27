/* TEST CONTAINER ONLY. qemu-user cannot run setuid ARM programs, so the install test uses this
 * native static helper in place of sudo. Never install it on a real machine. */
#define _GNU_SOURCE
#include <grp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
int main(int c, char **v) {
  int i = 1, uid = 0;
  for (; i < c && v[i][0] == '-'; i++) {
    if (!strcmp(v[i], "--")) { i++; break; }
    if (!strcmp(v[i], "-v") || !strcmp(v[i], "-k") || !strcmp(v[i], "-K")) return 0;
    if (!strcmp(v[i], "-u")) { i++; if (i < c && strcmp(v[i], "root")) uid = 1000; }
    else if (!strcmp(v[i], "-p")) i++;
    else if (strcmp(v[i], "-n") && strcmp(v[i], "-E") && strcmp(v[i], "-H") && strcmp(v[i], "-S")) {
      fprintf(stderr, "test-sudo: unsupported option %s\n", v[i]); return 2; }
  }
  for (; i < c && strchr(v[i], '=') && v[i][0] != '/'; i++) putenv(v[i]);
  if (i >= c) return 0;
  setenv("SUDO_USER", "tester", 1); setenv("SUDO_UID", "1000", 1); setenv("SUDO_GID", "1000", 1);
  if (!uid) { setenv("HOME", "/root", 1); setenv("USER", "root", 1); }
  gid_t g = uid; if (setgroups(1, &g) || setgid(uid) || setuid(uid)) { perror("test-sudo"); return 1; }
  execvp(v[i], v + i); perror(v[i]); return 127;
}
