cd $(dirname $0)

DEBIAN_FRONTEND=noninteractive

cd ../opus
export OPUS_INSTALL_DIR=$PWD/../_opusinstall
cmake -B _build -DCMAKE_INSTALL_PREFIX=$OPUS_INSTALL_DIR -DBUILD_SHARED_LIBS=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON
cmake --build _build --config Release --parallel $(nproc)
cmake --install _build --config Release
# hack to make ffmpeg configure opus properly due to missing libm
sed -i '/^Libs:/ s/$/ -lm/' ../_opusinstall/lib/pkgconfig/opus.pc
export PKG_CONFIG_PATH=$PWD/../_opusinstall/lib/pkgconfig:$PKG_CONFIG_PATH

cd ../openh264
make -j$(nproc)
make install-static PREFIX=$PWD/../_openh264install
export PKG_CONFIG_PATH=$PWD/../_openh264install/lib/pkgconfig:$PKG_CONFIG_PATH

function check_ffmpeg() {
  if [ ! -z "$FFMPEG_NO_REBUILD" ]
  then
    if [ -f ffmpeg ]
    then
      echo "FFmpeg already built, skipping build."
      exit 0
    fi
  fi
}

cd ../nv-codec-headers
make install PREFIX=../_nvinstall
export PKG_CONFIG_PATH=$PWD/../_nvinstall/lib/pkgconfig:$PKG_CONFIG_PATH

cd ../FFmpeg

ARCH=$(arch)
if [ "$ARCH" = "x86_64" ]
then
    pushd ../libvpl
    export VPL_INSTALL_DIR=`pwd`/../_vplinstall
    cmake -B _build -DCMAKE_INSTALL_PREFIX=$VPL_INSTALL_DIR -DBUILD_SHARED_LIBS=OFF
    cmake --build _build --parallel $(nproc)
    cmake --install _build
    export PKG_CONFIG_PATH=$PWD/../_vplinstall/lib/pkgconfig:$PKG_CONFIG_PATH
    popd

    check_ffmpeg

    echo "Building with NVIDIA GPU, CUDA, and Vulkan support"
    required_configs="CUDA CUDA_LLVM FFNVCODEC LIBDRM LIBGLSLANG LIBOPENH264 LIBOPUS LIBVPL NVDEC NVENC OPENCL VAAPI VULKAN ZLIB"
    ./configure --enable-libopenh264 --enable-encoder=libopenh264 --enable-libopus --enable-encoder=libopus --enable-decoder=libopus --enable-libvpl --enable-vaapi --enable-opencl --enable-libglslang --enable-cuda-llvm --enable-nvdec --enable-nvenc --disable-xlib --disable-libxcb --extra-cflags=-I/usr/local/cuda/include
else
    check_ffmpeg

    echo "Building with NVIDIA GPU, CUDA, and Vulkan support"
    required_configs="CUDA CUDA_LLVM FFNVCODEC LIBDRM LIBGLSLANG LIBOPENH264 LIBOPUS NVDEC NVENC OPENCL VAAPI VULKAN ZLIB"
    ./configure --enable-libopenh264 --enable-encoder=libopenh264 --enable-libopus --enable-encoder=libopus --enable-decoder=libopus --enable-vaapi --enable-opencl --enable-vulkan --enable-libglslang --enable-cuda-llvm --enable-nvdec --enable-nvenc --disable-xlib --disable-libxcb
fi

if [ "$?" != "0" ]
then
  exit 1
fi

# Fail if a build dependency silently disappeared from the runner image.
for config in $required_configs
do
  if ! grep -q "^CONFIG_${config}=yes" ffbuild/config.mak
  then
    echo "ERROR: CONFIG_${config} was not enabled by configure."
    exit 1
  fi
done

make -j$(nproc)
if [ "$?" != "0" ]
then
  exit 1
fi

if ldd ffmpeg | grep -qiE "glslang|SPIRV|shaderc"
then
  echo "ERROR: ffmpeg dynamically links the shader compiler; binaries will not be portable."
  ldd ffmpeg | grep -iE "glslang|SPIRV|shaderc"
  exit 1
fi

exit 0
