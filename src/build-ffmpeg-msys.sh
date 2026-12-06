cd $(dirname $0)

# The libraries below are built before FFmpeg configure, so install the MSYS2
# toolchain up front instead of relying on a pre-provisioned runner.
pacman -S --noconfirm --needed yasm nasm pkg-config clang diffutils make

cd ../nv-codec-headers
make install PREFIX=../_nvinstall
export PKG_CONFIG_PATH=$PWD/../_nvinstall/lib/pkgconfig:$PKG_CONFIG_PATH

cd ../libvpl
export VPL_INSTALL_DIR=$PWD/../_vplinstall
cmake -B _build -DCMAKE_INSTALL_PREFIX=$VPL_INSTALL_DIR -DBUILD_SHARED_LIBS=OFF -DUSE_MSVC_STATIC_RUNTIME=ON -DMINGW_LIBS="-ladvapi32 -lmsvcrt -lole32"
cmake --build _build --config Release --parallel $(nproc)
cmake --install _build --config Release
export PKG_CONFIG_PATH=$PWD/../_vplinstall/lib/pkgconfig:$PKG_CONFIG_PATH

cd ../opus
export OPUS_INSTALL_DIR=$PWD/../_opusinstall
cmake -B _build -DCMAKE_INSTALL_PREFIX=$OPUS_INSTALL_DIR -DBUILD_SHARED_LIBS=OFF -DOPUS_STATIC_RUNTIME=ON
cmake --build _build --config Release --parallel $(nproc)
cmake --install _build --config Release
export PKG_CONFIG_PATH=$PWD/../_opusinstall/lib/pkgconfig:$PKG_CONFIG_PATH

cd ../openh264
make -j$(nproc) OS=msvc
make install-static OS=msvc PREFIX=$PWD/../_openh264install
export PKG_CONFIG_PATH=$PWD/../_openh264install/lib/pkgconfig:$PKG_CONFIG_PATH

cd ../FFmpeg
chmod +x ../src/clang-cuda.sh

if [ ! -z "$FFMPEG_NO_REBUILD" ]
then
  if [ -f ffmpeg.exe ]
  then
    echo "FFmpeg already built, skipping build."
    exit 0
  fi
fi

export PKG_CONFIG_PATH=$PKG_CONFIG_PATH:$PWD/../src/pkgconfig

# the --enable-nvdec is necessary for build sanity checking, the build will configure
# successfully if nvidia stuff is missing, even though it is required for --enable-cuda-llvm
# no open cl yet, need to do this https://github.com/m-ab-s/media-autobuild_suite/issues/1301#issuecomment-627800902

# Vulkan SDK 1.3.296.0 is installed by the CI workflow; the hardcoded path is
# in src/pkgconfig/glslang.pc and binding.gyp.

# Newer MSYS2 clang no longer accepts FFmpeg's default sm_30 target; use
# Maxwell-class PTX, which is forward-compatible with newer NVIDIA GPUs.
./configure --disable-filter=gfxcapture --enable-libopenh264 --enable-encoder=libopenh264 --enable-libopus --enable-encoder=libopus --enable-decoder=libopus --enable-libvpl --enable-libglslang --enable-cuda-llvm --enable-nvdec --nvcc="$PWD/../src/clang-cuda.sh" --nvccflags="--cuda-gpu-arch=sm_52 -O2" --toolchain=msvc
if [ "$?" != "0" ]
then
  exit 1
fi

for config in CUDA CUDA_LLVM FFNVCODEC LIBGLSLANG LIBOPENH264 LIBOPUS LIBVPL NVDEC NVENC VULKAN
do
  if ! grep -q "^CONFIG_${config}=yes" ffbuild/config.mak
  then
    echo "ERROR: CONFIG_${config} was not enabled by configure."
    exit 1
  fi
done

make -j$(nproc)
exit $?
