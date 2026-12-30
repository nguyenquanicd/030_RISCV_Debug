# 030_RISCV_Debug — RISC-V Debug System IP

## IP overview and status

Debug subsystem for RISC-V SoCs: JTAG Test Access Port (TAP) and Debug Transport Module (DTM), Debug Module Interface (DMI), Debug Module (DM) with abstract commands, program buffer and system bus access, core Debug Mode support, trigger module (Sdtrig), processor trace (E-Trace / N-Trace) and multi-hart / security features, so that standard host software (OpenOCD + GDB) can connect through a standard JTAG probe.

**Status:** Specification, RTL and simulation-based verification are done; engineer review is open. Not run: CDC and RDC tools, synthesis with a target library and STA, netlist simulation, formal proof, OpenOCD with a real probe. The trace features and the trigger module are not part of this IP; the triggers are in the hart.

Features: JTAG DTM, up to 32 harts, abstract commands, program buffer, system bus access (AXI4), halt and resume groups, external triggers, authentication port, optional hardened debug gate, optional asynchronous wrapper toward the NoC.

## Key documents

- `spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md` — design specification; module specifications in `modules/`.
- `rtl/filelist.f` — RTL of `m_rvdbg_top`; add `filelist_syn.f` when `VLSIT_SYNTHESIS` is defined, `filelist_async.f` for the wrapper, and `filelist_dm.f` for `m_rvdbg_dm_top`, the DM with a DMI port instead of JTAG for a debug network (HDS section 6.7).
- `sdc/`, `dft/` — timing constraints, scan-mode constraint and falling-edge flop list.
- `lint/run_lint.py`, `rtl/param_elab/run_param_elab.py` — lint and parameter elaboration, with their summaries.
- `verification/dv_spec.md`, `verification/bug_report.md` — verification specification with results, and bug report.
- `verification/scripts/run_sim.py` — build and run of the IP testbench (`verification/tb`).
- `verification/system/scripts/sys_run.py` — system tests SYS01 to SYS05 with two CVA6 harts; needs the repository VLSIT_RISCV_CPU (variable `VLSIT_RV32_CPU`). SYS03 to SYS05 need a CPU with hardware triggers and are skipped otherwise.
- `verification/system/scripts/ocd_run.py` — tests OCD01 to OCD10 with OpenOCD 0.12.0 on the same model; connection, build and run steps in `dv_spec.md` G.11.
- `verification/system/scripts/gdb_run.py` — tests GDB01 to GDB05 with GDB 18.1 through OpenOCD; results in `dv_spec.md` G.12.
- `tools/README.md` — set-up of a new computer; `tools/setup_env.py install` unpacks the OpenOCD and GDB packages stored in `tools/pkg/` (Windows).
- `review/` — implementation review.
- `research/vlsit_research_report.md` — feature, architecture, integration, licence and patent study (when complete).
- `research/vlsit_research_protocol.md` — frozen search protocol and search log.
- `research/vlsit_source_manifest.csv` — registered sources with SHA-256.

## Tổng quan IP và trạng thái

Hệ thống debug cho SoC RISC-V: JTAG TAP và DTM, bus DMI, Debug Module (DM) với abstract command, program buffer và system bus access, hỗ trợ Debug Mode trong core, trigger module (Sdtrig), trace bộ xử lý (E-Trace / N-Trace) và các tính năng đa hart / bảo mật, để phần mềm host tiêu chuẩn (OpenOCD + GDB) kết nối qua JTAG probe tiêu chuẩn.

**Trạng thái:** Đã có đặc tả, RTL và kiểm chứng bằng mô phỏng; kỹ sư chưa duyệt xong. Chưa chạy: công cụ CDC và RDC, tổng hợp với thư viện đích và STA, mô phỏng netlist, formal, OpenOCD với probe thật. Trace và trigger module không thuộc IP này; trigger nằm trong hart.

## Tài liệu chính

- `spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md` — đặc tả thiết kế; đặc tả từng module trong `modules/`.
- `rtl/filelist.f` — RTL của `m_rvdbg_top`; thêm `filelist_syn.f` khi định nghĩa `VLSIT_SYNTHESIS`, thêm `filelist_async.f` cho wrapper, thêm `filelist_dm.f` cho `m_rvdbg_dm_top`, DM có cổng DMI thay cho JTAG để dùng với mạng debug (HDS mục 6.7).
- `sdc/`, `dft/` — ràng buộc timing, ràng buộc scan và danh sách flop cạnh xuống.
- `lint/run_lint.py`, `rtl/param_elab/run_param_elab.py` — lint và elaboration theo tham số, kèm bảng tổng kết.
- `verification/dv_spec.md`, `verification/bug_report.md` — đặc tả kiểm chứng kèm kết quả, và báo cáo lỗi.
- `verification/scripts/run_sim.py` — build và chạy testbench của IP (`verification/tb`).
- `verification/system/scripts/sys_run.py` — test hệ thống SYS01 đến SYS05 với hai hart CVA6; cần kho VLSIT_RISCV_CPU (biến `VLSIT_RV32_CPU`). SYS03 đến SYS05 cần CPU có hardware trigger, nếu không có thì được bỏ qua.
- `verification/system/scripts/ocd_run.py` — test OCD01 đến OCD10 với OpenOCD 0.12.0 trên cùng mô hình; cách kết nối, build và chạy ở `dv_spec.md` G.11.
- `verification/system/scripts/gdb_run.py` — test GDB01 đến GDB05 với GDB 18.1 qua OpenOCD; kết quả ở `dv_spec.md` G.12.
- `tools/README.md` — cách cài đặt trên máy mới; `tools/setup_env.py install` giải nén các gói OpenOCD và GDB có sẵn trong `tools/pkg/` (Windows).
- `review/` — báo cáo review.
- `research/vlsit_research_report.md` — nghiên cứu tính năng, kiến trúc, tích hợp, bản quyền và sáng chế (khi hoàn thành).
- `research/vlsit_research_protocol.md` — giao thức tìm kiếm đã cố định và nhật ký tìm kiếm.
- `research/vlsit_source_manifest.csv` — danh sách nguồn đã đăng ký kèm SHA-256.
