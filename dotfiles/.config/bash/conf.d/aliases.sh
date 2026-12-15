# 常用命令的短写。
# 全部定义为函数：运行期解析，参数通过 "$@" 转发给包装的命令；
# 包装同名命令时用 command 绕过函数自身，避免递归。

# ─── File Listing ───
function ls { eza -al --color=always --group-directories-first --icons=always "$@"; }
function la { eza -a --color=always --group-directories-first --icons=always "$@"; }
function ll { eza -l --color=always --group-directories-first --icons=always "$@"; }
function lt { eza -aT --color=always --group-directories-first --icons=always "$@"; }
function l. { eza -a | grep -e '^\.' "$@"; }

# ─── Navigation ───
function .. { cd .. "$@"; }
function ... { cd ../.. "$@"; }
function .... { cd ../../.. "$@"; }
function ..... { cd ../../../.. "$@"; }
function ...... { cd ../../../../.. "$@"; }

# ─── Search ───
function grep { command grep --color=auto "$@"; }
function fgrep { command fgrep --color=auto "$@"; }
function egrep { command egrep --color=auto "$@"; }
function rg { command rg --color=auto "$@"; }

# ─── Package Management ───
function sps { sudo pacman -S --needed "$@"; }
function update { sudo pacman -Syu "$@"; }
function delete { sudo pacman -R "$@"; }
function all_delete { sudo pacman -Rns "$@"; }
function cleanup { sudo pacman -Rns $(pacman -Qtdq) "$@"; }
function mirror { sudo cachyos-rate-mirrors "$@"; }
function gitpkg { pacman -Q | grep -i "\-git" | wc -l "$@"; }

# ─── Publish (绕开镜像, 直连上游) ───
# npm 的 registry 默认指向只读镜像 npmmirror, 发布必须走 npmjs.org;
# cargo 的 [source.crates-io] replace-with 只改下载源, 但这里仍显式指定 crates-io 以免歧义。
function npm-pub { npm stage publish --registry=https://registry.npmjs.org/ "$@"; }
function cargo-pub { cargo publish --registry crates-io "$@"; }

# ─── System ───
function jctl { journalctl -p 3 -xb "$@"; }
function hw { hwinfo --short "$@"; }
function s { systemctl suspend "$@"; }
function psmem { ps auxf | sort -nr -k 4 "$@"; }
function psmem10 { ps auxf | sort -nr -k 4 | head -10 "$@"; }

# ─── Download & Archive ───
function tarnow { tar -acf "$@"; }
function untar { tar -zxvf "$@"; }
function wget { command wget -c "$@"; }
function a { aria2c -c "$@"; }

# ─── App Shortcuts ───
function n { nvim "$@"; }
function lg { lazygit "$@"; }
function mc { cd ~/.config/mise "$@"; }
function mr { __bash_mise_refresh "$@"; }
function ms { mise run setup-all "$@"; }
function ap { ansible-playbook "$@"; }
function zl { zmx-select "$@"; }
function vn { video-note "$@"; }
function ds { fx --provider deepseek --model deepseek-flash --effort max "$@"; }
function mx { fx --provider minimax-cn --model MiniMax-M4 --effort max "$@"; }
