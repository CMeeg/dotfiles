@echo off
rem A stand-in for pwsh in the bootstrap tests: writes its arguments to %FAKE_PWSH_LOG% and exits with %FAKE_PWSH_EXIT%.
echo %*> "%FAKE_PWSH_LOG%"
exit /b %FAKE_PWSH_EXIT%
