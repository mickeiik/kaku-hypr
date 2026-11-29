-- Emoji: Super+; — on AZERTY that's the key with the "." legend (it types ;
-- without Shift). It opens a window with emoji only, in a grid: type to search
-- by name ("smile", "heart", "flag France"...), Enter or a click types the emoji
-- where the cursor is and copies it. Esc closes.
hl.bind("SUPER + semicolon", hl.dsp.exec_cmd("qs ipc call emoji toggle"), { description = "Emoji picker" })
