#define WIN32_LEAN_AND_MEAN
#define UNICODE
#include <windows.h>
#include <xaudio2.h>

#include <array>
#include <cstring>

extern "C" IMAGE_DOS_HEADER __ImageBase;
struct lua_State;

namespace {
constexpr int kFirstWaveResource = 101;
constexpr UINT32 kSampleRate = 44100;
constexpr UINT32 kBlockAlign = 4;
constexpr UINT32 kFirstDelayMs = 50;
constexpr UINT32 kRepeatDelayMs = 180;
constexpr UINT32 kWavHeaderBytes = 44;
constexpr char kWaveFormat[] = "WAVEfmt \x10\0\0\0\x01\0\x02\0\x44\xAC\0\0\x10\xB1\x02\0\x04\0\x10\0data";

std::array<IXAudio2SourceVoice*, 12> voices{};
// These buffers must remain available until XAudio2 has finished reading them.
const BYTE silence[kSampleRate * kBlockAlign * (kFirstDelayMs + 2 * kRepeatDelayMs) / 1000]{};
std::array<XAUDIO2_BUFFER, 4> samples{};
INIT_ONCE prepared = INIT_ONCE_STATIC_INIT;
SRWLOCK queueLock = SRWLOCK_INIT;
bool ready = false;

bool ReadSample(HMODULE module, int id, XAUDIO2_BUFFER& sample) {
    const auto resource = FindResourceW(module, MAKEINTRESOURCEW(id), RT_RCDATA);
    const auto wave = resource ? LoadResource(module, resource) : nullptr;
    const auto pcm = wave ? static_cast<const BYTE*>(LockResource(wave)) : nullptr;
    const auto bytes = resource ? SizeofResource(module, resource) : 0;
    if (!pcm || bytes <= kWavHeaderBytes || std::memcmp(pcm, "RIFF", 4) != 0 ||
        std::memcmp(pcm + 8, kWaveFormat, sizeof(kWaveFormat) - 1) != 0) return false;

    DWORD dataBytes = 0;
    std::memcpy(&dataBytes, pcm + 40, sizeof(dataBytes));
    if (dataBytes != bytes - kWavHeaderBytes || dataBytes % kBlockAlign != 0) return false;

    sample.Flags = XAUDIO2_END_OF_STREAM;
    sample.AudioBytes = dataBytes;
    sample.pAudioData = pcm + kWavHeaderBytes;
    return true;
}

bool PrepareVoices() {
    auto module = reinterpret_cast<HMODULE>(&__ImageBase);
    for (std::size_t i = 0; i < samples.size(); ++i) {
        if (!ReadSample(module, kFirstWaveResource + static_cast<int>(i), samples[i])) return false;
    }

    IXAudio2* audio = nullptr;
    if (FAILED(XAudio2Create(&audio))) return false;
    IXAudio2MasteringVoice* master = nullptr;
    auto result = audio->CreateMasteringVoice(&master, XAUDIO2_DEFAULT_CHANNELS,
        XAUDIO2_DEFAULT_SAMPLERATE, 0, nullptr, nullptr, AudioCategory_GameEffects);
    if (SUCCEEDED(result)) {
        const WAVEFORMATEX format{WAVE_FORMAT_PCM, 2, kSampleRate, kSampleRate * kBlockAlign, kBlockAlign, 16, 0};
        for (auto& voice : voices) {
            result = audio->CreateSourceVoice(&voice, &format, XAUDIO2_VOICE_NOPITCH);
            if (FAILED(result)) break;
        }
    }

    // UE4SS can close its Lua VM while the audio engine still holds buffers.
    HMODULE pinned = nullptr;
    if (SUCCEEDED(result) && GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
        GET_MODULE_HANDLE_EX_FLAG_PIN, reinterpret_cast<LPCWSTR>(&__ImageBase), &pinned)) {
        return true;
    }

    for (auto voice : voices) {
        if (voice) voice->DestroyVoice();
    }
    if (master) master->DestroyVoice();
    audio->Release();
    return false;
}

BOOL CALLBACK PrepareOnce(PINIT_ONCE, PVOID, PVOID*) {
    const auto com = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (SUCCEEDED(com) || com == RPC_E_CHANGED_MODE) ready = PrepareVoices();
    if (SUCCEEDED(com)) CoUninitialize();
    return TRUE;
}

bool QueueCues(UINT32 first, UINT32 count) {
    if (!ready) return false;
    AcquireSRWLockExclusive(&queueLock);
    std::array<IXAudio2SourceVoice*, 3> available{};
    UINT32 found = 0;
    for (auto voice : voices) {
        XAUDIO2_VOICE_STATE state{};
        voice->GetState(&state, XAUDIO2_VOICE_NOSAMPLESPLAYED);
        if (state.BuffersQueued == 0) available[found++] = voice;
        if (found == count) break;
    }

    bool played = found == count;
    for (UINT32 i = 0; i < found; ++i) {
        auto voice = available[i];
        const UINT32 delayMs = kFirstDelayMs + i * kRepeatDelayMs;
        XAUDIO2_BUFFER lead{};
        lead.pAudioData = silence;
        lead.AudioBytes = (kSampleRate * delayMs / 1000) * kBlockAlign;

        auto result = voice->SubmitSourceBuffer(&lead);
        if (SUCCEEDED(result)) result = voice->SubmitSourceBuffer(&samples[first - 1 + i]);
        if (SUCCEEDED(result)) result = voice->Start();
        if (FAILED(result)) {
            voice->Stop();
            voice->FlushSourceBuffers();
            played = false;
        }
    }
    ReleaseSRWLockExclusive(&queueLock);
    return played;
}
}

// Lua passes true as its only argument. A successful call returns it from the stack.
extern "C" __declspec(dllexport) int PrepareMomentumAudio(lua_State*) {
    return InitOnceExecuteOnce(&prepared, PrepareOnce, nullptr, nullptr) && ready ? 1 : 0;
}
extern "C" __declspec(dllexport) int PlayMomentum1(lua_State*) { return QueueCues(1, 1) ? 1 : 0; }
extern "C" __declspec(dllexport) int PlayMomentum2(lua_State*) { return QueueCues(2, 1) ? 1 : 0; }
extern "C" __declspec(dllexport) int PlayMomentum3(lua_State*) { return QueueCues(3, 1) ? 1 : 0; }
extern "C" __declspec(dllexport) int PlayMomentum4(lua_State*) { return QueueCues(4, 1) ? 1 : 0; }
extern "C" __declspec(dllexport) int PlayMomentum12(lua_State*) { return QueueCues(1, 2) ? 1 : 0; }
extern "C" __declspec(dllexport) int PlayMomentum23(lua_State*) { return QueueCues(2, 2) ? 1 : 0; }
extern "C" __declspec(dllexport) int PlayMomentum123(lua_State*) { return QueueCues(1, 3) ? 1 : 0; }
