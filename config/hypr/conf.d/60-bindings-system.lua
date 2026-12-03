-- System monitor: Ctrl+Shift+Esc opens the system panel on the bar (CPU, memory,
-- GPU, disk and network use, the busiest processes, ending one).
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd("qs ipc call bar toggle system"), { description = "System monitor (CPU, memory, processes)" })
