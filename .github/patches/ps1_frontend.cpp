// Frontend libretro com vídeo, áudio e entrada de joypad PS1 via máscara de 16 bits.
#include <aaudio/AAudio.h>
#include <android/log.h>
#include <android/native_window.h>
#include <android/native_window_jni.h>
#include <dlfcn.h>
#include <jni.h>
#include <algorithm>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdarg>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <vector>
#include <mutex>
#include <string>
#include <thread>
#include "libretro.h"

#define TAG "Ps1Frontend"
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, TAG, __VA_ARGS__)
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, TAG, __VA_ARGS__)

namespace {
constexpr const char* kCoreLib = "libps1core.so";
void* openCore(const std::string& dir) {
  if (!dir.empty()) {
    void* h = dlopen((dir + "/" + kCoreLib).c_str(), RTLD_NOW | RTLD_LOCAL);
    if (h) return h;
    LOGI("dlopen por caminho falhou: %s", dlerror());
  }
  return dlopen(kCoreLib, RTLD_NOW | RTLD_LOCAL);
}
struct CoreApi {
  void (*retro_init)(); void (*retro_deinit)(); unsigned (*retro_api_version)();
  void (*retro_get_system_info)(retro_system_info*);
  void (*retro_get_system_av_info)(retro_system_av_info*);
  void (*retro_set_environment)(retro_environment_t);
  void (*retro_set_video_refresh)(retro_video_refresh_t);
  void (*retro_set_audio_sample)(retro_audio_sample_t);
  void (*retro_set_audio_sample_batch)(retro_audio_sample_batch_t);
  void (*retro_set_input_poll)(retro_input_poll_t);
  void (*retro_set_input_state)(retro_input_state_t);
  bool (*retro_load_game)(const retro_game_info*); void (*retro_unload_game)();
  void (*retro_run)();
  size_t (*retro_serialize_size)() = nullptr;
  bool (*retro_serialize)(void*, size_t) = nullptr;
  bool (*retro_unserialize)(const void*, size_t) = nullptr;
};
struct State {
  CoreApi api{}; void* handle = nullptr;
  std::string systemDir, saveDir, nativeDir, lastError;
  std::mutex winMu; ANativeWindow* window = nullptr;
  int geomW = 0, geomH = 0;
  retro_pixel_format pixelFormat = RETRO_PIXEL_FORMAT_0RGB1555;
  retro_system_av_info av{}; bool gameLoaded = false, coreInited = false;
  std::thread thread; std::atomic<bool> running{false}, paused{true};
  std::mutex mu; std::mutex coreMu; std::condition_variable cv; AAudioStream* audio = nullptr;
  std::atomic<uint32_t> inputMask{0};
  std::mutex frameMu; std::vector<uint16_t> lastFrame; int frameW = 0, frameH = 0;
};
State g;

bool loadApi(void* h, CoreApi& a) {
#define SYM(n) a.n = reinterpret_cast<decltype(a.n)>(dlsym(h, #n)); if (!a.n) { LOGE("símbolo ausente: %s", #n); return false; }
  SYM(retro_init) SYM(retro_deinit) SYM(retro_api_version)
  SYM(retro_get_system_info) SYM(retro_get_system_av_info)
  SYM(retro_set_environment) SYM(retro_set_video_refresh)
  SYM(retro_set_audio_sample) SYM(retro_set_audio_sample_batch)
  SYM(retro_set_input_poll) SYM(retro_set_input_state)
  SYM(retro_load_game) SYM(retro_unload_game) SYM(retro_run)
#undef SYM
  a.retro_serialize_size = reinterpret_cast<decltype(a.retro_serialize_size)>(dlsym(h, "retro_serialize_size"));
  a.retro_serialize = reinterpret_cast<decltype(a.retro_serialize)>(dlsym(h, "retro_serialize"));
  a.retro_unserialize = reinterpret_cast<decltype(a.retro_unserialize)>(dlsym(h, "retro_unserialize"));
  return true;
}
void RETRO_CALLCONV on_log(enum retro_log_level level, const char* fmt, ...) {
  int prio = level >= RETRO_LOG_ERROR ? ANDROID_LOG_ERROR : level == RETRO_LOG_WARN ? ANDROID_LOG_WARN : ANDROID_LOG_DEBUG;
  va_list ap; va_start(ap, fmt); __android_log_vprint(prio, "Ps1Core", fmt, ap); va_end(ap);
}
bool RETRO_CALLCONV on_env(unsigned cmd, void* data) {
  switch (cmd) {
    case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY: *static_cast<const char**>(data) = g.systemDir.c_str(); return true;
    case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY: *static_cast<const char**>(data) = g.saveDir.c_str(); return true;
    case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT: {
      auto f = *static_cast<const retro_pixel_format*>(data);
      if (f != RETRO_PIXEL_FORMAT_RGB565) return false;
      g.pixelFormat = f; return true;
    }
    case RETRO_ENVIRONMENT_GET_LOG_INTERFACE: static_cast<retro_log_callback*>(data)->log = on_log; return true;
    case RETRO_ENVIRONMENT_GET_CAN_DUPE: *static_cast<bool*>(data) = true; return true;
    case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE: *static_cast<bool*>(data) = false; return true;
    default: return false;
  }
}
void RETRO_CALLCONV on_video(const void* data, unsigned w, unsigned h, size_t pitch) {
  if (!data) return;
  {
    std::lock_guard<std::mutex> frameLock(g.frameMu);
    g.frameW = static_cast<int>(w);
    g.frameH = static_cast<int>(h);
    g.lastFrame.resize(static_cast<size_t>(w) * h);
    const auto* frameSrc = static_cast<const uint8_t*>(data);
    for (unsigned y = 0; y < h; ++y) {
      std::memcpy(g.lastFrame.data() + static_cast<size_t>(y) * w,
                  frameSrc + static_cast<size_t>(y) * pitch,
                  static_cast<size_t>(w) * sizeof(uint16_t));
    }
  }
  std::lock_guard<std::mutex> lk(g.winMu);
  if (!g.window) return;
  if (static_cast<int>(w) != g.geomW || static_cast<int>(h) != g.geomH) {
    ANativeWindow_setBuffersGeometry(g.window, w, h, WINDOW_FORMAT_RGB_565); g.geomW = w; g.geomH = h;
  }
  ANativeWindow_Buffer buf; if (ANativeWindow_lock(g.window, &buf, nullptr) != 0) return;
  auto* src = static_cast<const uint8_t*>(data); auto* dst = static_cast<uint8_t*>(buf.bits);
  const int rows = std::min<int>(h, buf.height);
  const size_t bytes = static_cast<size_t>(std::min<int>(w, buf.width)) * 2;
  for (int y = 0; y < rows; ++y) std::memcpy(dst + static_cast<size_t>(y) * buf.stride * 2, src + y * pitch, bytes);
  ANativeWindow_unlockAndPost(g.window);
}
size_t RETRO_CALLCONV on_audio_batch(const int16_t* data, size_t frames) {
  if (!g.audio) return frames;
  size_t done = 0; int zeros = 0;
  while (done < frames && g.running && zeros < 3) {
    aaudio_result_t r = AAudioStream_write(g.audio, data + done * 2, static_cast<int32_t>(frames - done), 100LL * 1000 * 1000);
    if (r < 0) break; zeros = (r == 0) ? zeros + 1 : 0; done += static_cast<size_t>(r);
  }
  return frames;
}
void RETRO_CALLCONV on_audio_sample(int16_t l, int16_t r) { int16_t s[2] = {l, r}; on_audio_batch(s, 1); }
void RETRO_CALLCONV on_input_poll() {}
int16_t RETRO_CALLCONV on_input_state(unsigned port, unsigned device, unsigned index, unsigned id) {
  if (port != 0 || device != RETRO_DEVICE_JOYPAD || index != 0 || id >= 16) return 0;
  return (g.inputMask.load(std::memory_order_relaxed) & (1u << id)) ? 1 : 0;
}
void openAudio() {
  const int rate = static_cast<int>(g.av.timing.sample_rate);
  AAudioStreamBuilder* b = nullptr; if (AAudio_createStreamBuilder(&b) != AAUDIO_OK) return;
  AAudioStreamBuilder_setDirection(b, AAUDIO_DIRECTION_OUTPUT);
  AAudioStreamBuilder_setFormat(b, AAUDIO_FORMAT_PCM_I16);
  AAudioStreamBuilder_setChannelCount(b, 2);
  AAudioStreamBuilder_setSampleRate(b, rate > 0 ? rate : 44100);
  if (AAudioStreamBuilder_openStream(b, &g.audio) != AAUDIO_OK) { LOGE("AAudio: falha ao abrir stream; emulação sem áudio"); g.audio = nullptr; }
  AAudioStreamBuilder_delete(b);
}
void runLoop() {
  using clk = std::chrono::steady_clock;
  const double fps = g.av.timing.fps > 0 ? g.av.timing.fps : 60.0;
  const auto frame = std::chrono::duration_cast<clk::duration>(std::chrono::duration<double>(1.0 / fps));
  auto next = clk::now();
  while (g.running) {
    { std::unique_lock<std::mutex> lk(g.mu); g.cv.wait(lk, [] { return !g.paused || !g.running; }); next = clk::now(); }
    while (g.running && !g.paused) {
      { std::lock_guard<std::mutex> coreLock(g.coreMu); g.api.retro_run(); }
      if (!g.audio) { next += frame; std::this_thread::sleep_until(next); }
    }
  }
}
void stopInternal() {
  g.running = false; g.paused = false; g.inputMask.store(0); g.cv.notify_all();
  if (g.thread.joinable()) g.thread.join();
  if (g.audio) { AAudioStream_requestStop(g.audio); AAudioStream_close(g.audio); g.audio = nullptr; }
  if (g.gameLoaded) { g.api.retro_unload_game(); g.gameLoaded = false; }
  if (g.coreInited) { g.api.retro_deinit(); g.coreInited = false; }
  if (g.handle) { dlclose(g.handle); g.handle = nullptr; }
  g.paused = true;
}
std::string jstr(JNIEnv* env, jstring s) {
  const char* c = env->GetStringUTFChars(s, nullptr); std::string out(c ? c : "");
  if (c) env->ReleaseStringUTFChars(s, c); return out;
}
} // namespace

extern "C" {
JNIEXPORT jobjectArray JNICALL Java_app_ps1core_Ps1Native_probe(JNIEnv* env, jobject, jstring nativeDir) {
  void* h = openCore(jstr(env, nativeDir)); if (!h) { LOGI("núcleo ausente: %s", dlerror()); return nullptr; }
  CoreApi a{}; jobjectArray out = nullptr;
  if (loadApi(h, a) && a.retro_api_version() == RETRO_API_VERSION) {
    retro_system_info si{}; a.retro_get_system_info(&si);
    jclass sc = env->FindClass("java/lang/String"); out = env->NewObjectArray(3, sc, nullptr);
    env->SetObjectArrayElement(out, 0, env->NewStringUTF(si.library_name ? si.library_name : ""));
    env->SetObjectArrayElement(out, 1, env->NewStringUTF(si.library_version ? si.library_version : ""));
    env->SetObjectArrayElement(out, 2, env->NewStringUTF(si.valid_extensions ? si.valid_extensions : ""));
  }
  dlclose(h); return out;
}
JNIEXPORT void JNICALL Java_app_ps1core_Ps1Native_init(JNIEnv* env, jobject, jstring sys, jstring save, jstring nativeDir) {
  g.nativeDir = jstr(env, nativeDir); g.systemDir = jstr(env, sys); g.saveDir = jstr(env, save);
}
JNIEXPORT void JNICALL Java_app_ps1core_Ps1Native_setSurface(JNIEnv* env, jobject, jobject surface) {
  std::lock_guard<std::mutex> lk(g.winMu);
  if (g.window) { ANativeWindow_release(g.window); g.window = nullptr; }
  g.geomW = g.geomH = 0; if (surface) g.window = ANativeWindow_fromSurface(env, surface);
}
JNIEXPORT jboolean JNICALL Java_app_ps1core_Ps1Native_loadGame(JNIEnv* env, jobject, jstring jpath) {
  stopInternal(); g.lastError.clear(); g.pixelFormat = RETRO_PIXEL_FORMAT_0RGB1555;
  const std::string path = jstr(env, jpath);
  g.handle = openCore(g.nativeDir);
  if (!g.handle) { g.lastError = std::string("dlopen: ") + dlerror(); return JNI_FALSE; }
  if (!loadApi(g.handle, g.api) || g.api.retro_api_version() != RETRO_API_VERSION) {
    g.lastError = "núcleo incompatível com a API libretro"; stopInternal(); return JNI_FALSE;
  }
  g.api.retro_set_environment(on_env); g.api.retro_init(); g.coreInited = true;
  g.api.retro_set_video_refresh(on_video); g.api.retro_set_audio_sample(on_audio_sample);
  g.api.retro_set_audio_sample_batch(on_audio_batch); g.api.retro_set_input_poll(on_input_poll);
  g.api.retro_set_input_state(on_input_state);
  retro_system_info si{}; g.api.retro_get_system_info(&si);
  if (!si.need_fullpath) { g.lastError = "núcleo exige conteúdo em memória (não suportado)"; stopInternal(); return JNI_FALSE; }
  retro_game_info gi{}; gi.path = path.c_str();
  if (!g.api.retro_load_game(&gi)) { g.lastError = "o núcleo recusou o jogo: " + path; stopInternal(); return JNI_FALSE; }
  g.gameLoaded = true;
  if (g.pixelFormat != RETRO_PIXEL_FORMAT_RGB565) { g.lastError = "formato de pixel do núcleo não suportado (esperado RGB565)"; stopInternal(); return JNI_FALSE; }
  g.api.retro_get_system_av_info(&g.av); openAudio(); return JNI_TRUE;
}
JNIEXPORT jdoubleArray JNICALL Java_app_ps1core_Ps1Native_videoInfo(JNIEnv* env, jobject) {
  double w = g.av.geometry.base_width, h = g.av.geometry.base_height;
  double ar = g.av.geometry.aspect_ratio > 0 ? g.av.geometry.aspect_ratio : (h > 0 ? w / h : 4.0 / 3.0);
  jdoubleArray out = env->NewDoubleArray(3); jdouble v[3] = {w, h, ar}; env->SetDoubleArrayRegion(out, 0, 3, v); return out;
}

JNIEXPORT jintArray JNICALL Java_app_ps1core_Ps1Native_captureFrame(JNIEnv* env, jobject) {
  std::vector<uint16_t> pixels;
  int width = 0, height = 0;
  {
    std::lock_guard<std::mutex> lock(g.frameMu);
    width = g.frameW;
    height = g.frameH;
    if (width <= 0 || height <= 0 || g.lastFrame.empty()) return nullptr;
    pixels = g.lastFrame;
  }
  const size_t count = pixels.size();
  if (count > 16000000u) return nullptr;
  jintArray out = env->NewIntArray(static_cast<jsize>(count + 2));
  if (!out) return nullptr;
  std::vector<jint> packed(count + 2);
  packed[0] = width;
  packed[1] = height;
  for (size_t i = 0; i < count; ++i) packed[i + 2] = static_cast<jint>(pixels[i]);
  env->SetIntArrayRegion(out, 0, static_cast<jsize>(packed.size()), packed.data());
  return out;
}
JNIEXPORT void JNICALL Java_app_ps1core_Ps1Native_start(JNIEnv*, jobject) {
  if (!g.gameLoaded) return;
  if (g.audio) AAudioStream_requestStart(g.audio);
  g.paused = false;
  if (!g.thread.joinable()) { g.running = true; g.thread = std::thread(runLoop); }
  g.cv.notify_all();
}
JNIEXPORT void JNICALL Java_app_ps1core_Ps1Native_pause(JNIEnv*, jobject) {
  g.paused = true; if (g.audio) AAudioStream_requestPause(g.audio);
}
JNIEXPORT void JNICALL Java_app_ps1core_Ps1Native_setInput(JNIEnv*, jobject, jint mask) {
  g.inputMask.store(static_cast<uint32_t>(mask), std::memory_order_relaxed);
}
JNIEXPORT jboolean JNICALL Java_app_ps1core_Ps1Native_saveState(JNIEnv* env, jobject, jstring jpath) {
  if (!g.gameLoaded || !g.api.retro_serialize_size || !g.api.retro_serialize) return JNI_FALSE;
  std::lock_guard<std::mutex> lock(g.coreMu);
  const size_t size = g.api.retro_serialize_size();
  if (size == 0 || size > 256u * 1024u * 1024u) return JNI_FALSE;
  std::vector<uint8_t> data(size);
  if (!g.api.retro_serialize(data.data(), data.size())) return JNI_FALSE;
  const std::string path = jstr(env, jpath);
  std::ofstream out(path, std::ios::binary | std::ios::trunc);
  if (!out) return JNI_FALSE;
  out.write(reinterpret_cast<const char*>(data.data()), static_cast<std::streamsize>(data.size()));
  return out.good() ? JNI_TRUE : JNI_FALSE;
}
JNIEXPORT jboolean JNICALL Java_app_ps1core_Ps1Native_loadState(JNIEnv* env, jobject, jstring jpath) {
  if (!g.gameLoaded || !g.api.retro_serialize_size || !g.api.retro_unserialize) return JNI_FALSE;
  std::lock_guard<std::mutex> lock(g.coreMu);
  const size_t expected = g.api.retro_serialize_size();
  if (expected == 0 || expected > 256u * 1024u * 1024u) return JNI_FALSE;
  const std::string path = jstr(env, jpath);
  std::ifstream in(path, std::ios::binary);
  if (!in) return JNI_FALSE;
  in.seekg(0, std::ios::end);
  const auto length = in.tellg();
  if (length <= 0 || static_cast<size_t>(length) != expected) return JNI_FALSE;
  in.seekg(0, std::ios::beg);
  std::vector<uint8_t> data(expected);
  in.read(reinterpret_cast<char*>(data.data()), static_cast<std::streamsize>(data.size()));
  if (!in) return JNI_FALSE;
  return g.api.retro_unserialize(data.data(), data.size()) ? JNI_TRUE : JNI_FALSE;
}
JNIEXPORT void JNICALL Java_app_ps1core_Ps1Native_stop(JNIEnv*, jobject) { stopInternal(); }
JNIEXPORT jstring JNICALL Java_app_ps1core_Ps1Native_lastError(JNIEnv* env, jobject) {
  return env->NewStringUTF(g.lastError.c_str());
}
} // extern "C"
