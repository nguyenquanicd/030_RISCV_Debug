# 030_RISCV_Debug — RISC-V Debug System IP

## IP overview and status

Debug subsystem for RISC-V SoCs: JTAG Test Access Port (TAP) and Debug Transport Module (DTM), Debug Module Interface (DMI), Debug Module (DM) with abstract commands, program buffer and system bus access, core Debug Mode support, trigger module (Sdtrig), processor trace (E-Trace / N-Trace) and multi-hart / security features, so that standard host software (OpenOCD + GDB) can connect through a standard JTAG probe.

**Status:** Research stage. The feature study (`full` profile) is in `research/`. No specification or RTL yet.

## Key documents

- `research/vlsit_research_report.md` — feature, architecture, integration, licence and patent study (when complete).
- `research/vlsit_research_protocol.md` — frozen search protocol and search log.
- `research/vlsit_source_manifest.csv` — registered sources with SHA-256.

## Tổng quan IP và trạng thái

Hệ thống debug cho SoC RISC-V: JTAG TAP và DTM, bus DMI, Debug Module (DM) với abstract command, program buffer và system bus access, hỗ trợ Debug Mode trong core, trigger module (Sdtrig), trace bộ xử lý (E-Trace / N-Trace) và các tính năng đa hart / bảo mật, để phần mềm host tiêu chuẩn (OpenOCD + GDB) kết nối qua JTAG probe tiêu chuẩn.

**Trạng thái:** Giai đoạn nghiên cứu. Báo cáo tính năng (profile `full`) nằm trong `research/`. Chưa có đặc tả hay RTL.

## Tài liệu chính

- `research/vlsit_research_report.md` — nghiên cứu tính năng, kiến trúc, tích hợp, bản quyền và sáng chế (khi hoàn thành).
- `research/vlsit_research_protocol.md` — giao thức tìm kiếm đã cố định và nhật ký tìm kiếm.
- `research/vlsit_source_manifest.csv` — danh sách nguồn đã đăng ký kèm SHA-256.
