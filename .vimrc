" =============================================================================
" SCRIPT INFORMATION
" =============================================================================
" File Name    : .vimrc
" Description  : A usable offline Vim baseline with optional native packages
"
" Author       : Nick Southorn
" Created      : 2019-12-30
" Version      : 2.0.0
" Last Updated : 2026-12-30
"
" =============================================================================
" ENVIRONMENT & DEPENDENCIES
" =============================================================================
" Language     : Vimscript
" Runtime      : Vim 8+ with normal features, not a tiny build
" Platform     : Linux
" Dependencies : None for baseline; optional plugins listed in
"                examples/vim-plugins.txt; no Nerd Font required
" Permissions  : User access; use sudoedit for privileged files
"
" =============================================================================
" DESCRIPTION
" =============================================================================
" Keep editing functional before plugins are installed. No network operations
" or plugin updates are performed at startup. Native packages under
" ~/.vim/pack can add the original enhancements. Personal changes belong in
" ~/.vimrc.local. Settings and autocommands are safe to reload.
"
" =============================================================================
" USAGE
" =============================================================================
" Syntax:
"   vim [FILE ...]
" Arguments:
"   FILE          Optional files to edit
" Examples:
"   vim notes.md
"   vim -Nu ~/.vimrc -i NONE
" Input        : Files and optional ~/.vimrc.local
" Output       : Editor settings; no downloads
"
" =============================================================================
" CHANGE HISTORY
" =============================================================================
" Version  Date        Author          Description
" -------  ----------  --------------  ---------------------------------------
" 2.0.0    2026-12-30  Nick Southorn   Offline baseline and optional packages
"
" Earlier change notes retained from the previous header:
" 1.3 - Added ALE plugin and YAML customisations
" 1.2 - 2021-01-04 - Updated folding config and split key mappings
" 1.1 - Added folding
" 1.0 - Configuration used before recorded release history
" =============================================================================

set nocompatible
set encoding=utf-8
set number
set relativenumber
set showcmd
set hidden
set splitbelow splitright
set incsearch
set ignorecase smartcase
set backspace=indent,eol,start
set foldmethod=marker
set foldmarker={{{,}}}
set foldlevel=99
syntax enable
filetype plugin indent on

nnoremap <C-h> <C-w>h
nnoremap <C-j> <C-w>j
nnoremap <C-k> <C-w>k
nnoremap <C-l> <C-w>l
nnoremap <silent> <C-Left> :vertical resize +3<CR>
nnoremap <silent> <C-Right> :vertical resize -3<CR>
nnoremap <silent> <C-Up> :resize +3<CR>
nnoremap <silent> <C-Down> :resize -3<CR>
nnoremap <Leader>th <C-w>t<C-w>H
nnoremap <Leader>tk <C-w>t<C-w>K
nnoremap <F9> za
xnoremap <F9> zf

augroup dotfiles
    autocmd!
    autocmd FileType * setlocal formatoptions-=c formatoptions-=r formatoptions-=o
    autocmd FileType yaml setlocal tabstop=2 softtabstop=2 shiftwidth=2 expandtab
    autocmd BufRead,BufNewFile *.h,*.c setlocal filetype=c.doxygen
    autocmd VimEnter * if exists(':NERDTree') == 2 && argc() == 0 && !exists('s:stdin') | NERDTree | endif
    autocmd StdinReadPre * let s:stdin = 1
augroup END

" Commands are resolved when the mapping is invoked, after native packages load.
nnoremap <silent> <C-n> :if exists(':NERDTreeToggle') == 2 <Bar> NERDTreeToggle <Bar> else <Bar> Explore <Bar> endif<CR>
nnoremap <F6> :if exists(':IndentLinesToggle') == 2 <Bar> IndentLinesToggle <Bar> endif<CR>
let g:airline#extensions#tabline#enabled = 1
let g:airline_powerline_fonts = 0
let g:airline#extensions#ale#enabled = 1
let g:NERDTreeDirArrowExpandable = '>'
let g:NERDTreeDirArrowCollapsible = 'v'
let g:NERDTreeShowHidden = 1
let g:NERDTreeMinimalUI = 1
let g:python_highlight_all = 1
let g:indentLine_char_list = ['|']
let g:ale_echo_msg_format = '[%linter%] %s [%severity%]'
let g:ale_sign_error = 'E'
let g:ale_sign_warning = 'W'
let g:ale_lint_on_text_changed = 'never'
let g:vimwiki_list = [{
    \ 'path': '~/Documents/notes/',
    \ 'template_path': '~/Documents/notes/templates/',
    \ 'template_default': 'default',
    \ 'syntax': 'markdown',
    \ 'ext': '.md',
    \ 'path_html': '~/Documents/notes/site_html/',
    \ 'custom_wiki2html': 'vimwiki_markdown',
    \ 'template_ext': '.tpl'}]
if filereadable(expand('~/.vimrc.local'))
    source ~/.vimrc.local
endif
