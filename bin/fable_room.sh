#!/bin/zsh
# A room for a reader of another model (a Fable, say), from blank ground: an empty directory, a brief, and, with
# --lean, one way to compile a Lean file against foam. Twice (2026-12-06, 2026-12-09) a Fable's permitted Lean command
# was refused, because a compound `cd … && lake …` doesn't match an allowed-tools prefix; a script in the room does.
#   bin/fable_room.sh DIR BRIEF.md [--lean] [--model MODEL]
# DIR must not exist yet. The reader may read anything, write only in DIR (by its brief), and with --lean run
# DIR/check.sh FILE.lean, which compiles only .lean files inside DIR. Runs in the foreground; answer.md lands in DIR.
set -e
dir=$1; brief=$2; shift 2
lean=0; model=claude-fable-5-2
while [[ $# -gt 0 ]]; do case $1 in --lean) lean=1;; --model) model=$2; shift;; esac; shift; done
[[ -e $dir ]] && { echo "refusing: $dir exists (a room starts empty)"; exit 1; }
mkdir -p $dir && cp $brief $dir/brief.md
tools="Read,Glob,Grep,Write,Edit"
ask="Please read $dir/brief.md and follow it."
if (( lean )); then
  cat > $dir/check.sh <<CHECK
#!/bin/zsh
f=\$(cd "\$(dirname "\$1")" && pwd)/\$(basename "\$1")
[[ \$f == $dir/* && \$f == *.lean ]] || { echo "check.sh compiles only .lean files in $dir"; exit 1; }
cd /Users/isaac/dev/foam && lake env lean "\$f"
CHECK
  chmod +x $dir/check.sh
  tools="$tools,Bash($dir/check.sh:*)"
  ask="$ask To compile a Lean file you've written there, run: $dir/check.sh <file>.lean"
fi
cd $dir && claude -p "$ask" --model $model --permission-mode default --allowedTools "$tools" > $dir/run.log 2>&1
echo "done: $(ls $dir | tr '\n' ' ')"
