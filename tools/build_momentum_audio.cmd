@echo off
setlocal
pushd "%~dp0.." || exit /b 1
if not exist artifacts mkdir artifacts
rc /nologo /fo artifacts\momentum_audio.res tools\momentum_audio.rc || exit /b 1
cl /nologo /LD /O2 /MT /W4 /WX /Brepro /Foartifacts\momentum_audio.obj tools\momentum_audio.cpp artifacts\momentum_audio.res /link /Brepro /IMPLIB:artifacts\momentum_audio.lib /OUT:Audio\MomentumAudio.dll xaudio2.lib ole32.lib || exit /b 1
popd
