;; extends
; Notebook cells: a fenced code block is a cell. Used by
; lua/notebook/keymaps.lua for ]j / [j motions and ij / aj text objects.
(fenced_code_block (code_fence_content) @code_cell.inner) @code_cell.outer
