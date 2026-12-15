// CAudioVolume.c: get and set the output volume of a CoreAudio device.
//
// Tries, in order:
// 1. VirtualMainVolume ('vmvl'), the level the keyboard volume keys move. Its header,
//    AudioHardwareService.h, was removed from the public SDK in macOS 15, so the functions
//    are declared by hand below. Many devices (e.g. MacBook Pro speakers on macOS 15 and
//    later) no longer report it.
// 2. The device's main volume control (VolumeScalar on the main element).
// 3. The per-channel volume controls (channels 1 and 2), for devices with no main control.

#include "include/CAudioVolume.h"
#include <CoreAudio/CoreAudio.h>

// --- Manual declarations (symbols still present in AudioToolbox) ---

// kAudioHardwareServiceDeviceProperty_VirtualMainVolume = 'vmvl'
#define kVMVL ((AudioObjectPropertySelector)0x766d766cu)

extern OSStatus AudioHardwareServiceGetPropertyData(
    AudioObjectID inObjectID,
    const AudioObjectPropertyAddress *inAddress,
    UInt32 inQualifierDataSize,
    const void *inQualifierData,
    UInt32 *ioDataSize,
    void *outData);

extern OSStatus AudioHardwareServiceSetPropertyData(
    AudioObjectID inObjectID,
    const AudioObjectPropertyAddress *inAddress,
    UInt32 inQualifierDataSize,
    const void *inQualifierData,
    UInt32 inDataSize,
    const void *inData);

// --- Helpers ---

static AudioDeviceID default_output_device(void) {
    AudioDeviceID id = 0;
    UInt32 size = sizeof(id);
    AudioObjectPropertyAddress addr = {
        kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    AudioObjectGetPropertyData(kAudioObjectSystemObject, &addr, 0, NULL, &size, &id);
    return id;
}

static AudioObjectPropertyAddress scalar_address(UInt32 element) {
    AudioObjectPropertyAddress addr = { kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, element };
    return addr;
}

static int read_scalar(AudioDeviceID dev, UInt32 element, Float32 *out) {
    AudioObjectPropertyAddress addr = scalar_address(element);
    if (!AudioObjectHasProperty(dev, &addr)) return 0;
    UInt32 size = sizeof(*out);
    return AudioObjectGetPropertyData(dev, &addr, 0, NULL, &size, out) == noErr;
}

static int write_scalar(AudioDeviceID dev, UInt32 element, Float32 value) {
    AudioObjectPropertyAddress addr = scalar_address(element);
    Boolean settable = false;
    if (!AudioObjectHasProperty(dev, &addr)
        || AudioObjectIsPropertySettable(dev, &addr, &settable) != noErr || !settable) return 0;
    return AudioObjectSetPropertyData(dev, &addr, 0, NULL, sizeof(value), &value) == noErr;
}

// --- Public API ---

float caudio_get_volume(void) {
    return caudio_get_device_volume(default_output_device());
}

void caudio_set_volume(float volume) {
    caudio_set_device_volume(default_output_device(), volume);
}

float caudio_get_device_volume(unsigned int dev) {
    if (!dev) return -1.f;
    Float32 vol = 0.f;
    UInt32 size = sizeof(vol);
    AudioObjectPropertyAddress addr = { kVMVL, kAudioObjectPropertyScopeOutput, kAudioObjectPropertyElementMain };
    if (AudioHardwareServiceGetPropertyData(dev, &addr, 0, NULL, &size, &vol) == noErr) return (float)vol;

    if (read_scalar(dev, kAudioObjectPropertyElementMain, &vol)) return (float)vol;

    // Average whichever of the first two channels have a volume control.
    Float32 sum = 0.f, ch = 0.f;
    int count = 0;
    for (UInt32 element = 1; element <= 2; element++) {
        if (read_scalar(dev, element, &ch)) { sum += ch; count++; }
    }
    return count ? (float)(sum / count) : -1.f;
}

void caudio_set_device_volume(unsigned int dev, float volume) {
    if (!dev) return;
    Float32 vol = volume < 0.f ? 0.f : volume > 1.f ? 1.f : (Float32)volume;
    AudioObjectPropertyAddress addr = { kVMVL, kAudioObjectPropertyScopeOutput, kAudioObjectPropertyElementMain };
    if (AudioHardwareServiceSetPropertyData(dev, &addr, 0, NULL, sizeof(vol), &vol) == noErr) return;

    if (write_scalar(dev, kAudioObjectPropertyElementMain, vol)) return;

    for (UInt32 element = 1; element <= 2; element++) write_scalar(dev, element, vol);
}
