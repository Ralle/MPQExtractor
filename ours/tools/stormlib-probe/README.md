`read-all-files.cpp`: opens each archive given on the command line, enumerates every file and reads it.
Build against a StormLib compiled with ASan/UBSan to check a patch:

    F="-fsanitize=address,undefined -g -O1 -fno-omit-frame-pointer"
    cmake -S work/StormLib -B /tmp/asan -DCMAKE_BUILD_TYPE=Debug -DSTORM_USE_BUNDLED_LIBRARIES=ON \
          -DCMAKE_C_FLAGS="$F" -DCMAKE_CXX_FLAGS="$F" && make -C /tmp/asan -j8
    g++ $F -Iwork/StormLib/src tools/stormlib-probe/read-all-files.cpp -o /tmp/probe /tmp/asan/libstorm.a -lz -lbz2
    ASAN_OPTIONS=detect_leaks=0 /tmp/probe tests/samples/*.w3x

(Use recoverable UBSan: the misaligned load at SFileAttributes.cpp:201 is an upstream finding.)
