#include <cstdio>
#include <cstdlib>
#include "StormLib.h"
int main(int argc, char **argv) {
  for (int i = 1; i < argc; i++) {
    HANDLE h = NULL;
    if (!SFileOpenArchive(argv[i], 0, MPQ_OPEN_READ_ONLY, &h)) { printf("%s OPEN_FAIL %u\n", argv[i], SErrGetLastError()); continue; }
    SFILE_FIND_DATA fd; HANDLE hf = SFileFindFirstFile(h, "*", &fd, NULL); int ok = 0, bad = 0;
    if (hf) { do {
      HANDLE f = NULL;
      if (!SFileOpenFileEx(h, fd.cFileName, 0, &f)) { bad++; continue; }
      DWORD size = SFileGetFileSize(f, NULL);
      if (size != SFILE_INVALID_SIZE && size < (64u << 20)) {
        char *buf = (char *)malloc(size ? size : 1); DWORD got = 0;
        if (SFileReadFile(f, buf, size, &got, NULL)) ok++; else bad++;
        free(buf);
      } else bad++;
      SFileCloseFile(f);
    } while (SFileFindNextFile(hf, &fd)); SFileFindClose(hf); }
    printf("%s opened: %d ok, %d failed\n", argv[i], ok, bad);
    SFileCloseArchive(h);
  }
}
