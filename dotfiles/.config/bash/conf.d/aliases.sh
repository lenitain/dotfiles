# 别名：常用命令的短写。
# 不带尾随空格：bash 的尾随空格会让下一个词也参与别名展开。

# ─── File Listing ───
alias ls='eza -al --color=always --group-directories-first --icons=always'
alias la='eza -a --color=always --group-directories-first --icons=always'
alias ll='eza -l --color=always --group-directories-first --icons=always'
alias lt='eza -aT --color=always --group-directories-first --icons=always'
alias l.="eza -a | grep -e '^\.'"

# ─── Navigation ───
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias .....='cd ../../../..'
alias ......='cd ../../../../..'

# ─── Search ───
alias grep='grep --color=auto'
alias fgrep='fgrep --color=auto'
alias egrep='egrep --color=auto'
alias rg='rg --color=auto'

# ─── Package Management ───
alias sps='sudo pacman -S --needed'
alias update='sudo pacman -Syu'
alias delete='sudo pacman -R'
alias all_delete='sudo pacman -Rns'
alias cleanup='sudo pacman -Rns $(pacman -Qtdq)'
alias mirror='sudo cachyos-rate-mirrors'
alias gitpkg='pacman -Q | grep -i "\-git" | wc -l'

# ─── Publish (绕开镜像, 直连上游) ───
# npm 的 registry 默认指向只读镜像 npmmirror, 发布必须走 npmjs.org;
# cargo 的 [source.crates-io] replace-with 只改下载源, 但这里仍显式指定 crates-io 以免歧义。
alias npm-pub='npm stage publish --registry=https://registry.npmjs.org/'
alias cargo-pub='cargo publish --registry crates-io'

# ─── System ───
alias jctl='journalctl -p 3 -xb'
alias hw='hwinfo --short'
alias s='systemctl suspend'
alias psmem='ps auxf | sort -nr -k 4'
alias psmem10='ps auxf | sort -nr -k 4 | head -10'

# ─── Download & Archive ───
alias tarnow='tar -acf'
alias untar='tar -zxvf'
alias wget='wget -c'
alias a='aria2c -c'

# ─── App Shortcuts ───
alias n='nvim'
alias lg='lazygit'
alias mc='cd ~/.config/mise'
alias mr='__bash_mise_refresh'
alias ms='mise run setup-all'
alias ap='ansible-playbook'
alias zl='zmx-select'
alias vn='video-note'
alias ds='fx --provider deepseek --model deepseek-flash --effort max'
alias mx='fx --provider minimax-cn --model MiniMax-M3.1-Flash --effort max'
