@echo off
setlocal
if not exist results mkdir results
call xvlog rtl\fir_engine.v rtl\fir_axil.v tb\tb_fir_axil.v
if errorlevel 1 exit /b 1
call xelab tb_fir_axil -s sim_fir
if errorlevel 1 exit /b 1
call xsim sim_fir -runall -log results\xsim.log
if errorlevel 1 exit /b 1
echo Simulation log written to results\xsim.log
