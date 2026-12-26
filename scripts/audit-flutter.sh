#!/usr/bin/env bash
# ==============================================================================
# Flutter Ultimate Deterministic Static Code Audit
# Compatible with macOS (Bash 3.2+), Linux, and Windows (Git Bash).
# ==============================================================================
set -euo pipefail

SCRIPT_VERSION="1.10.0"

# usage [code]: --help prints to stdout and exits 0; CLI errors print to stderr and exit 2.
usage() {
  local code="${1:-2}"
  local text="Usage: $0 [--target <dir>] [--json | --sarif] [--fail-on CRITICAL|HIGH|MEDIUM|LOW] [--strict] [--disable ID[,ID...]] [--uri-prefix <dir>] [--exclude <glob[,glob...]>] [--respect-ignore]
  --disable         leave these rule IDs (e.g. P27,GDPR-01) out of every output format and the exit code
  --uri-prefix      prepend <dir> to every SARIF artifactLocation.uri (use when --target is a repository subdirectory)
  --exclude         do not scan Dart files whose path relative to --target matches a glob ('*' any characters
                    including '/', '?' one character), e.g. 'lib/generated/*,*.gr.dart'; it does not apply to
                    the configuration rules: turn GDPR-* and LINT-* off with --disable
  --respect-ignore  leave out K01 where the code carries the analyzer's '// ignore: use_build_context_synchronously'
                    (line above, or any line of the reported statement) or '// ignore_for_file:' with that lint"
  if (( code == 0 )); then
    echo "$text"
  else
    echo "$text" >&2
  fi
  exit "$code"
}

TARGET_PATH="."
JSON_MODE=false
SARIF_MODE=false
STRICT_MODE=false
FAIL_ON="CRITICAL"
DISABLED=""
URI_PREFIX=""
EXCLUDE=""
RESPECT_IGNORE=false
KNOWN_RULES=" K01 W01 W03 W05 W06 W14 W21 P03 P07 P12 P19 P21 P26 P27 P32 LINT-01 LINT-02 GDPR-01 GDPR-02 GDPR-03 GDPR-04 "

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)
      if [[ $# -lt 2 || -z "$2" || "$2" == -* ]]; then
        echo "Error: --target requires a directory argument" >&2
        usage
      fi
      TARGET_PATH="$2"
      shift 2
      ;;
    --json)
      JSON_MODE=true
      shift
      ;;
    --sarif)
      SARIF_MODE=true
      shift
      ;;
    --strict)
      STRICT_MODE=true
      shift
      ;;
    --fail-on)
      if [[ $# -lt 2 ]] || ! [[ "$2" =~ ^(CRITICAL|HIGH|MEDIUM|LOW)$ ]]; then
        echo "Error: --fail-on requires one of CRITICAL, HIGH, MEDIUM, LOW" >&2
        usage
      fi
      FAIL_ON="$2"
      shift 2
      ;;
    --disable)
      if [[ $# -lt 2 || -z "$2" || "$2" == -* ]]; then
        echo "Error: --disable requires a comma-separated list of rule IDs" >&2
        usage
      fi
      DISABLED+=",$2"
      shift 2
      ;;
    --uri-prefix)
      if [[ $# -lt 2 || -z "$2" || "$2" == -* ]]; then
        echo "Error: --uri-prefix requires a directory argument" >&2
        usage
      fi
      URI_PREFIX=$(printf '%s' "$2" | sed -E 's#\\#/#g; s#/+#/#g; s#^\./##; s#/$##')
      shift 2
      ;;
    --exclude)
      if [[ $# -lt 2 || -z "$2" || "$2" == -* || "$2" == ,* || "$2" == *, || "$2" == *,,* ]]; then
        echo "Error: --exclude requires a comma-separated list of non-empty glob patterns" >&2
        usage
      fi
      EXCLUDE+=",$2"
      shift 2
      ;;
    --respect-ignore)
      RESPECT_IGNORE=true
      shift
      ;;
    -h|--help)
      usage 0
      ;;
    -*)
      echo "Error: Unknown option '$1'" >&2
      usage
      ;;
    *)
      if [[ "$TARGET_PATH" == "." ]]; then
        TARGET_PATH="$1"
        shift
      else
        echo "Error: Unexpected positional argument '$1'" >&2
        usage
      fi
      ;;
  esac
done

if [[ "$JSON_MODE" = true && "$SARIF_MODE" = true ]]; then
  echo "Error: --json and --sarif are mutually exclusive" >&2
  usage
fi

IFS=',' read -r -a disabled_arr <<< "${DISABLED#,}"
for d in "${disabled_arr[@]+"${disabled_arr[@]}"}"; do
  if [[ -z "$d" || "$KNOWN_RULES" != *" $d "* ]]; then
    echo "Error: --disable got unknown rule ID '$d'" >&2
    usage
  fi
done
DISABLED="${DISABLED},"
IFS=',' read -r -a exclude_arr <<< "${EXCLUDE#,}"

if [[ ! -d "$TARGET_PATH" ]]; then
  echo "Error: Target directory '$TARGET_PATH' does not exist" >&2
  exit 2
fi

TARGET_DIR="$(cd "$TARGET_PATH" && pwd)"
FINDINGS=()

add_finding() {
  local file="$1"
  local line="$2"
  local severity="$3"
  local trap_id="$4"
  local message="$5"
  [[ "$DISABLED" == *",$trap_id,"* ]] && return 0
  local rel_file="${file#"$TARGET_DIR"/}"
  local rec="$severity|$trap_id|$rel_file|$line|$message"
  local existing
  if (( ${#FINDINGS[@]} > 0 )); then
    for existing in "${FINDINGS[@]}"; do
      [[ "$existing" == "$rec" ]] && return 0
    done
  fi
  FINDINGS+=("$rec")
}

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

is_suppressed() {
  local target_line="$1"
  local trap="$2"
  if (( target_line > 1 )); then
    local prev="${raw_lines[$((target_line - 2))]}"
    if [[ "$prev" =~ //[[:space:]]*flutter-ultimate:ignore[[:space:]]+$trap ]]; then
      return 0
    fi
  fi
  return 1
}

# --respect-ignore: the analyzer's "// ignore: use_build_context_synchronously" on the line above the reported
# line, or on any line of the reported statement (up to the first line ending in ";", at most 20 lines).
re_lint_ignore='//[[:space:]]*ignore:(.*[^A-Za-z0-9_])?use_build_context_synchronously([^A-Za-z0-9_]|$)'
re_lint_ignore_file='//[[:space:]]*ignore_for_file:(.*[^A-Za-z0-9_])?use_build_context_synchronously([^A-Za-z0-9_]|$)'
re_stmt_end=';[[:space:]]*(//.*)?$'
lint_ignored() {
  local n="$1" k
  [[ "$RESPECT_IGNORE" = true ]] || return 1
  [[ "$file_lint_ignored" = true ]] && return 0
  (( n > 1 )) && [[ "${raw_lines[$((n - 2))]}" =~ $re_lint_ignore ]] && return 0
  for ((k=n-1; k<total_lines && k<n+19; k++)); do
    [[ "${raw_lines[$k]}" =~ $re_lint_ignore ]] && return 0
    [[ "${raw_lines[$k]}" =~ $re_stmt_end ]] && break
  done
  return 1
}

# Splits "if (COND) REST" (first if on the line) into if_cond and if_rest; an unclosed condition runs to the line end.
split_if() {
  local text c ch pd=0
  if_cond=""; if_rest=""
  [[ "$1" =~ (^|[^A-Za-z0-9_])if[[:space:]]*\((.*)$ ]] || return 1
  text="${BASH_REMATCH[2]}"
  for ((c=0; c<${#text}; c++)); do
    ch="${text:c:1}"
    [[ "$ch" == "(" ]] && pd=$((pd + 1))
    [[ "$ch" == ")" ]] && pd=$((pd - 1))
    if (( pd < 0 )); then
      if_rest="${text:c+1}"
      break
    fi
  done
  if_cond="${text:0:c}"
}

# implies_mounted COND true|false: does COND having that value prove that "mounted" is true?
re_mounted='^([A-Za-z_$][A-Za-z0-9_$]*[?!]?\.)*mounted([[:space:]]*==[[:space:]]*true)?$'
implies_mounted() {
  local cond="$1" value="$2" op part c start pd
  cond="${cond#"${cond%%[![:space:]]*}"}"
  cond="${cond%"${cond##*[![:space:]]}"}"
  for op in '||' '&&'; do
    [[ "$cond" == *"$op"* ]] || continue
    start=0; pd=0
    # "a || b" being true (or "a && b" being false) proves it only when every part does; otherwise one part is enough
    local every=false found=false result
    if [[ "$op$value" == '||true' || "$op$value" == '&&false' ]]; then every=true; fi
    result=$every
    for ((c=0; c<=${#cond}; c++)); do
      case "${cond:c:1}" in
        '('|'['|'{') pd=$((pd + 1)) ;;
        ')'|']'|'}') pd=$((pd - 1)) ;;
      esac
      if (( pd == 0 )) && [[ "${cond:c:2}" == "$op" ]] || { [[ "$found" = true ]] && (( c == ${#cond} )); }; then
        found=true
        part="${cond:start:c-start}"
        start=$((c + 2))
        if implies_mounted "$part" "$value"; then
          [[ "$every" = false ]] && result=true
        else
          [[ "$every" = true ]] && result=false
        fi
        c=$((c + 1))
      fi
    done
    if [[ "$found" = true ]]; then
      [[ "$result" = true ]]
      return
    fi
  done
  if [[ "$cond" == '!'* ]]; then
    [[ "$value" = true ]] && value=false || value=true
    implies_mounted "${cond#!}" "$value"
    return
  fi
  if [[ "$cond" == '('*')' ]]; then
    implies_mounted "${cond:1:${#cond}-2}" "$value"
    return
  fi
  [[ "$value" = true && "$cond" =~ $re_mounted ]]
}

# --- Disposal helpers (used by the W01/W03/W06/W14 pass; globals set per State class) ---
# A variable is State-owned when it is initialised at field level or declared as a field.
state_owned() {
  local var="$1" at_field_level="$2"
  [[ "$at_field_level" = true ]] && return 0
  [[ "$field_decls" == *"|$var|"* ]] && return 0
  return 1
}
# Methods of the class in which "var.action(" occurs (space separated).
released_where() {
  printf '%s' "$release_index" | tr '|' '\n' | { grep -E "^$1:$2:" || true; } | cut -d: -f3 | LC_ALL=C sort -u | tr '\n' ' '
}
# A release is reachable when it sits in dispose() itself or in a method dispose() calls (one level).
reachable_from_dispose() {
  local m
  for m in "$@"; do
    [[ "$m" == "dispose" ]] && return 0
    [[ "$dispose_calls" == *"|$m|"* ]] && return 0
  done
  return 1
}
release_msg() { # var kind action where
  local list
  if [[ -n "${4// /}" ]]; then
    list=$(printf '%s' "$4" | sed -E 's/ +$//; s/ /(), /g')
    printf "Resource '%s' (%s) is created by this State; '%s.%s()' exists only in %s(), which dispose() never calls (static heuristic: verify ownership and cleanup path)." "$1" "$2" "$1" "$3" "$list"
  else
    printf "Resource '%s' (%s) is created by this State but '%s.%s()' was not found in dispose() or in any method dispose() calls (static heuristic: verify ownership and cleanup path)." "$1" "$2" "$1" "$3"
  fi
}

# Dart source with comments and string contents removed; code inside ${...} stays. One output line per input line.
strip_dart() {
  LC_ALL=C awk '
    BEGIN { sp = 0; quote[0] = "" }
    {
      out = ""; n = length($0); i = 1
      while (i <= n) {
        c = substr($0, i, 1)
        if (in_comment) {
          if (substr($0, i, 2) == "*/") { in_comment = 0; i += 2 } else i++
        } else if (quote[sp] == "") {
          if (substr($0, i, 2) == "//") break
          if (substr($0, i, 2) == "/*") { in_comment = 1; i += 2; continue }
          if (c == "\"" || c == "\047") {
            q = (substr($0, i, 3) == (c c c)) ? (c c c) : c
            raw = (substr($0, 1, i - 1) ~ /(^|[^A-Za-z0-9_$])r$/)
            sp++; quote[sp] = q; is_raw[sp] = raw
            out = out q; i += length(q); continue
          }
          out = out c; i++
          if (sp > 0 && c == "{") braces[sp]++
          if (sp > 0 && c == "}") { braces[sp]--; if (braces[sp] < 0) sp-- }
        } else if (!is_raw[sp] && c == "\\") {
          i += 2
        } else if (!is_raw[sp] && substr($0, i, 2) == "${") {
          sp++; quote[sp] = ""; braces[sp] = 0
          out = out "${"; i += 2
        } else if (substr($0, i, length(quote[sp])) == quote[sp]) {
          out = out quote[sp]; i += length(quote[sp]); sp--
        } else i++
      }
      if (length(quote[sp]) == 1) sp--
      print out
    }' "$1"
}

# find reports unreadable directories on stderr; a partial scan must not look like a clean one.
# Byte order on the path (same prefix, so same order as the path relative to --target); matches the PowerShell scanner's ordinal sort.
if ! dart_files=$(find "$TARGET_DIR" \( -name build -o -name .dart_tool -o -name .git \) -prune -o -type f -name "*.dart" -print | LC_ALL=C sort); then
  echo "Error: could not read every directory under '$TARGET_PATH'" >&2
  exit 1
fi

# 1. Scan Dart Files
re_navigator='Navigator\.[A-Za-z_][A-Za-z0-9_]*(<[^>]*>)?[[:space:]]*\('
while IFS= read -r file; do
  [[ -z "$file" ]] && continue
  rel_file="${file#"$TARGET_DIR"/}"
  if [[ "$rel_file" =~ (^|[\\/])(build|\.dart_tool|\.git)([\\/]|$) ]] || \
     [[ "$rel_file" =~ ^(test|integration_test)[\\/] ]] || \
     [[ "$file" =~ \.(g|freezed)\.dart$ ]]; then
    continue
  fi
  excluded=false
  for pat in "${exclude_arr[@]+"${exclude_arr[@]}"}"; do
    # shellcheck disable=SC2053 # unquoted on purpose: glob match, '*' also matches '/'
    [[ "$rel_file" == $pat ]] && excluded=true
  done
  [[ "$excluded" = true ]] && continue

  # raw_lines: the source as written, for the ignore comments; lines: code only, for every rule
  raw_lines=()
  while IFS= read -r l || [[ -n "$l" ]]; do
    raw_lines+=("$l")
  done < "$file"
  total_lines=${#raw_lines[@]}
  file_content=$(strip_dart "$file")
  lines=()
  while IFS= read -r l; do
    lines+=("$l")
  done <<< "$file_content"
  # $(...) drops trailing blank lines
  while (( ${#lines[@]} < total_lines )); do lines+=(""); done
  file_lint_ignored=false
  if [[ "$RESPECT_IGNORE" = true ]] && grep -qE "$re_lint_ignore_file" "$file"; then
    file_lint_ignored=true
  fi

  # Brace depth before/after every line (comment-only lines ignored); shared by K01 and the W pass
  depth_before=()
  depth_after=()
  cur_d=0
  for ((q=0; q<total_lines; q++)); do
    depth_before[q]=$cur_d
    if ! [[ "${lines[$q]}" =~ ^[[:space:]]*// ]]; then
      q_open="${lines[$q]//[^{]/}"
      q_close="${lines[$q]//[^\}]/}"
      cur_d=$((cur_d + ${#q_open} - ${#q_close}))
    fi
    depth_after[q]=$cur_d
  done

  in_build_or_paint=false
  brace_depth=0

  for ((i=0; i<total_lines; i++)); do
    line="${lines[$i]}"
    line_num=$((i + 1))

    # Skip pure single-line comment lines for code analysis
    if [[ "$line" =~ ^[[:space:]]*// ]]; then
      continue
    fi

    # Track entry and exit of build or paint methods
    if [[ "$line" =~ Widget[[:space:]]+build[[:space:]]*\(|void[[:space:]]+paint[[:space:]]*\( ]]; then
      in_build_or_paint=true
      brace_depth=0
    fi

    if [[ "$in_build_or_paint" = true ]]; then
      open_chars="${line//[^{]/}"
      close_chars="${line//[^\}]/}"
      opens=${#open_chars}
      closes=${#close_chars}
      brace_depth=$((brace_depth + opens - closes))
      if (( brace_depth <= 0 )) && (( opens > 0 || closes > 0 )); then
        in_build_or_paint=false
      fi
    fi

    # K01: Unprotected BuildContext across async gap
    # An arrow closure "() async => await x" has nothing after the await; skip it.
    if [[ "$line" =~ (^|[^A-Za-z0-9_.])await[[:space:]]+ ]] && ! [[ "$line" =~ =\>.*(^|[^A-Za-z0-9_.])await[[:space:]] ]]; then
      # Enclosing function body = nearest preceding block opener that is not control flow
      # and sits shallower than the await. The scan stops where that body closes, so a
      # guard placed before the await (or in a sibling block) never counts.
      await_depth=${depth_before[$i]}
      body_depth=-1
      for ((h=i; h>=0; h--)); do
        if (( depth_after[h] > depth_before[h] )) && (( depth_before[h] < await_depth )); then
          h_line="${lines[$h]}"
          if ! [[ "$h_line" =~ ^[[:space:]]*(if|else|for|while|do|switch|try|catch|finally|case|default|\})([^A-Za-z0-9_]|$) ]]; then
            body_depth=$((depth_before[h] + 1))
            break
          fi
        fi
      done
      (( body_depth < 0 )) && body_depth=0

      # Skip the rest of the awaited statement: a multi-line argument list holds
      # callbacks (dialog builders, onPressed) that run inside the call, not after it.
      scan_from=$((i + 1))
      p_open="${line//[^(]/}"
      p_close="${line//[^)]/}"
      paren=$(( ${#p_open} - ${#p_close} ))
      if (( paren > 0 )); then
        for ((j=i+1; j<total_lines; j++)); do
          p_open="${lines[$j]//[^(]/}"
          p_close="${lines[$j]//[^)]/}"
          paren=$(( paren + ${#p_open} - ${#p_close} ))
          if (( paren <= 0 )); then
            scan_from=$((j + 1))
            break
          fi
        done
      fi

      # Code after the awaited expression on the await line itself: "if (await x()) { Navigator.pop(context); }"
      [[ "$line" =~ (^|[^A-Za-z0-9_.])await[[:space:]]+(.*)$ ]]
      after_await="${BASH_REMATCH[2]}"
      await_tail=""
      pd=0
      for ((c=0; c<${#after_await}; c++)); do
        ch="${after_await:c:1}"
        if [[ "$ch" == "(" ]]; then
          pd=$((pd + 1))
        elif [[ "$ch" == ")" ]]; then
          pd=$((pd - 1))
        fi
        if (( pd < 0 )) || { [[ "$ch" == ";" ]] && (( pd == 0 )); }; then
          await_tail="${after_await:c+1}"
          break
        fi
      done
      if [[ "$await_tail" =~ [^[:space:]] ]]; then
        scan_from=$i
      fi
      # Depth of the block that holds the await, also when that block opens on the await line: "if (x) { await y(); }"
      tail_open="${await_tail//[^{]/}"
      tail_close="${await_tail//[^\}]/}"
      block_depth=$await_depth
      (( paren <= 0 )) && block_depth=$((depth_after[i] - ${#tail_open} + ${#tail_close}))

      safe_depth=-1   # code at this depth or deeper is protected by a guard in a nested block; -1 = none
      pending_neg_mounted_guard=false
      pending_neg_depth=0
      min_before=$block_depth

      for ((j=scan_from; j<total_lines; j++)); do
        f_line="${lines[$j]}"
        (( j == i )) && f_line="$await_tail"
        f_line_num=$((j + 1))
        f_before=${depth_before[$j]}
        f_after=${depth_after[$j]}
        (( j == i )) && f_before=$block_depth

        if (( f_before < body_depth )); then
          break
        fi
        if [[ "$f_line" =~ ^[[:space:]]*// ]]; then
          continue
        fi
        # Leaving the block that holds the await into its "else" / "else if" sibling: that branch never
        # runs after this await. Handles both "} else {" on one line and "else {" on its own line.
        # The closed block must contain the await and must not have been left since the await.
        if [[ "$f_line" =~ (^|[^A-Za-z0-9_])else([^A-Za-z0-9_]|$) ]] && [[ "$f_line" == *"{"* ]]; then
          closed_depth=$((f_before + 1))
          [[ "$f_line" =~ ^[[:space:]]*\} ]] && closed_depth=$f_before
        else
          closed_depth=-1
        fi
        if (( closed_depth > 0 && closed_depth <= block_depth && min_before >= closed_depth )); then
          # "} else { return; }" closes the branch on this line: nothing more to skip
          (( f_after < closed_depth )) && continue
          for ((e=j+1; e<total_lines; e++)); do
            if (( depth_after[e] < closed_depth )); then
              j=$e
              break
            fi
          done
          continue
        fi
        # "} else {" and "} catch (e) {" leave the previous block even though the depth is the same before and after
        f_low=$f_before
        [[ "$f_line" =~ ^[[:space:]]*\} ]] && f_low=$((f_before - 1))
        if (( f_low < min_before )) && [[ "$f_line" =~ [^[:space:]] ]]; then
          min_before=$f_low
        fi
        (( f_low < safe_depth )) && safe_depth=-1
        if [[ "$pending_neg_mounted_guard" = true ]] && (( f_low < pending_neg_depth )); then
          pending_neg_mounted_guard=false
        fi

        # Early exit when not mounted: "if (!mounted) return;", "if (!context.mounted) { return; }" or a multi-line block.
        # In a block that holds the await it covers everything after the await, in a nested block only that block.
        guard_depth=-1
        line_guarded=false
        if [[ "$f_line" == *mounted* ]] && split_if "$f_line"; then
          if implies_mounted "$if_cond" false; then
            if [[ "$if_rest" =~ ^[[:space:]]*(\{[[:space:]]*)?(return|throw)([^A-Za-z0-9_]|$) ]]; then
              guard_depth=$f_low
            elif (( f_after > f_low )); then
              pending_neg_mounted_guard=true
              pending_neg_depth=$f_after
            fi
          elif implies_mounted "$if_cond" true; then
            line_guarded=true
            (( f_after > f_low && safe_depth < 0 )) && safe_depth=$f_after
          fi
        elif [[ "$pending_neg_mounted_guard" = true ]] && [[ "$f_line" =~ (^|[^A-Za-z0-9_])(return|throw)([^A-Za-z0-9_]|$) ]]; then
          guard_depth=$((pending_neg_depth - 1))
        fi
        if (( guard_depth >= 0 )); then
          (( guard_depth <= min_before )) && break
          (( safe_depth < 0 )) && safe_depth=$guard_depth
          continue
        fi

        danger_op=""
        if [[ "$f_line" =~ (^|[^A-Za-z0-9_.])setState[[:space:]]*\( ]]; then
          danger_op="setState()"
        elif [[ "$f_line" =~ $re_navigator ]]; then
          danger_op="Navigator"
        elif [[ "$f_line" =~ (showDialog|showModalBottomSheet|showBottomSheet|showMenu|showDatePicker|showTimePicker)(\<[^\>]*\>)?[[:space:]]*\( ]]; then
          danger_op="Dialog"
        elif [[ "$f_line" =~ (ScaffoldMessenger\.of|Theme\.of|MediaQuery\.of)[[:space:]]*\([[:space:]]*context ]]; then
          danger_op="Context theme/messenger lookup"
        elif [[ "$f_line" =~ (^|[^A-Za-z0-9_.])context\.(read|watch|select|push|pop|go)[A-Za-z0-9_]*[[:space:]]*[\<\(] ]]; then
          danger_op="context extension method"
        fi

        if [[ -n "$danger_op" && "$line_guarded" = false ]] && (( safe_depth < 0 )); then
          if ! is_suppressed "$f_line_num" "K01" && ! lint_ignored "$f_line_num"; then
            add_finding "$file" "$f_line_num" "CRITICAL" "K01" "BuildContext ($danger_op) used after an await in the same function with no mounted guard in between (static heuristic: scans this function body only)."
            break
          fi
        fi

        if (( f_after < body_depth )); then
          break
        fi
      done
    fi

    # P03: Helper _buildX() methods instead of dedicated StatelessWidget
    if [[ "$line" =~ ^[[:space:]]*Widget[[:space:]]+(_build[A-Za-z0-9_]+)[[:space:]]*\( ]]; then
      method_name="${BASH_REMATCH[1]}"
      if ! is_suppressed "$line_num" "P03"; then
        add_finding "$file" "$line_num" "LOW" "P03" "Helper '$method_name()' rebuilds with parent. Consider extracting a const StatelessWidget for isolated rebuild boundaries."
      fi
    fi

    # P32: Instantiating Paint/Path inside build or paint
    if [[ "$in_build_or_paint" = true ]] && [[ "$line" =~ (final|var|Paint|Path)[[:space:]]+[A-Za-z0-9_]+[[:space:]]*=[[:space:]]*(new[[:space:]]+)?(Paint|Path)[[:space:]]*\([[:space:]]*\) ]]; then
      type_name="${BASH_REMATCH[3]}"
      if ! is_suppressed "$line_num" "P32"; then
        add_finding "$file" "$line_num" "HIGH" "P32" "Allocating $type_name inside build/paint causes GC churn. Cache as static final or member variable."
      fi
    fi

    # P07: MediaQuery.of() instead of MediaQuery.sizeOf()
    if [[ "$line" =~ MediaQuery\.of\([[:space:]]*context[[:space:]]*\)\.(size|padding|viewInsets|orientation|devicePixelRatio) ]]; then
      method="${BASH_REMATCH[1]}"
      if ! is_suppressed "$line_num" "P07"; then
        add_finding "$file" "$line_num" "HIGH" "P07" "MediaQuery.of(context).$method establishes broad dependency on MediaQueryData. Use MediaQuery.${method}Of(context) to narrow rebuild scope."
      fi
    fi

    # P12: Eager Future/Stream instantiation inside build()
    if [[ "$in_build_or_paint" = true ]] && [[ "$line" =~ (future|stream):[[:space:]]*[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)*[[:space:]]*\( ]]; then
      if ! is_suppressed "$line_num" "P12"; then
        add_finding "$file" "$line_num" "HIGH" "P12" "Eager asynchronous call inside builder resets on every rebuild. Cache Future/Stream in initState or state holder."
      fi
    fi

    # P19: Potentially expensive shrinkWrap
    if [[ "$line" =~ (^|[^A-Za-z0-9_])shrinkWrap:[[:space:]]*true ]]; then
      if ! is_suppressed "$line_num" "P19"; then
        add_finding "$file" "$line_num" "HIGH" "P19" "shrinkWrap: true triggers expensive layout passes when nested in scrollables. Consider CustomScrollView with Slivers for unbounded lists."
      fi
    fi

    # P21: Quadratic Multi-Pass Layout with IntrinsicHeight / IntrinsicWidth
    if [[ "$line" =~ (^|[^A-Za-z0-9_])Intrinsic(Height|Width)[[:space:]]*\( ]]; then
      dimension="${BASH_REMATCH[2]}"
      if ! is_suppressed "$line_num" "P21"; then
        add_finding "$file" "$line_num" "HIGH" "P21" "Intrinsic$dimension forces speculative layout passes. Profile layout cost or use bounded layout constraints."
      fi
    fi

    # P26: Opacity widget (word boundary to avoid AnimatedOpacity or SliverOpacity; skip literal 0.0/1.0)
    if [[ "$line" =~ (^|[^A-Za-z0-9_])Opacity[[:space:]]*\( ]]; then
      is_noop_opacity=false
      re_zero_one='opacity:[[:space:]]*(0(\.0+)?|1(\.0+)?)[[:space:]]*(,|$|\))'
      re_closing_paren='\)[[:space:]]*[,;]?$'
      for ((k=i; k<i+6 && k<total_lines; k++)); do
        k_line="${lines[$k]}"
        if [[ "$k_line" =~ $re_zero_one ]]; then
          is_noop_opacity=true
          break
        fi
        if (( k > i )) && [[ "$k_line" =~ $re_closing_paren ]]; then
          break
        fi
      done

      if [[ "$is_noop_opacity" = false ]] && ! is_suppressed "$line_num" "P26"; then
        add_finding "$file" "$line_num" "MEDIUM" "P26" "Opacity widget may introduce an offscreen compositing pass. For simple items use color alpha; for animations use FadeTransition."
      fi
    fi

    # P27: ClipRRect
    if [[ "$line" =~ (^|[^A-Za-z0-9_])ClipRRect[[:space:]]*\( ]]; then
      if ! is_suppressed "$line_num" "P27"; then
        add_finding "$file" "$line_num" "LOW" "P27" "ClipRRect introduces clipping overhead. Prefer BoxDecoration(borderRadius: ...) where clipping child content is not required."
      fi
    fi

  done

  # W01, W03, W06, W14: Disposal pairing checks scoped to State / ConsumerState classes & their dispose() methods
  re_state_class='class[[:space:]]+[A-Za-z0-9_]+[[:space:]]*(<[^{]*>)?[[:space:]]+extends[[:space:]]+(State|ConsumerState)<'
  if [[ "$file_content" =~ $re_state_class ]]; then
    controllers=(
      "TextEditingController"
      "AnimationController"
      "ScrollController"
      "TabController"
      "PageController"
      "FocusNode"
      "FocusScopeNode"
      "VideoPlayerController"
      "CameraController"
      "AppLifecycleListener"
    )

    for ((s=0; s<total_lines; s++)); do
      s_line="${lines[$s]}"
      [[ "$s_line" =~ (^|[^A-Za-z0-9_])class[[:space:]] ]] || continue
      # The class header may wrap, so read it up to its "{"
      class_header=""
      for ((h=s; h<total_lines; h++)); do
        class_header+="${lines[$h]} "
        [[ "${lines[$h]}" =~ [\{\;] ]] && break
      done
      if [[ "$class_header" =~ $re_state_class ]]; then
        state_class_start=$s
        state_class_end=$((total_lines - 1))
        class_base=${depth_before[$s]}
        for ((k=h+1; k<total_lines; k++)); do
          if (( depth_after[k] <= class_base )); then
            state_class_end=$k
            break
          fi
        done

        # Pass 1: field declarations, calls made from dispose(), and every release call with its enclosing method
        field_decls="|"
        dispose_calls="|"
        release_index="|"
        cur_method=""
        for ((m=state_class_start+1; m<=state_class_end; m++)); do
          m_line="${lines[$m]}"
          [[ "$m_line" =~ ^[[:space:]]*// ]] && continue
          if (( depth_before[m] == class_base + 1 )); then
            if [[ "$m_line" =~ ([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*\( ]]; then
              cur_method="${BASH_REMATCH[1]}"
            fi
            rest="$m_line"
            while [[ "$rest" =~ ([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*(=|\;)(.*)$ ]]; do
              field_decls+="${BASH_REMATCH[1]}|"
              rest="${BASH_REMATCH[3]}"
            done
          fi
          if [[ "$cur_method" == "dispose" ]]; then
            rest="$m_line"
            while [[ "$rest" =~ ([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*\((.*)$ ]]; do
              dispose_calls+="${BASH_REMATCH[1]}|"
              rest="${BASH_REMATCH[2]}"
            done
          fi
          rest="$m_line"
          while [[ "$rest" =~ ([A-Za-z_][A-Za-z0-9_]*)(\?\.|!\.|\.)(dispose|cancel|close)[[:space:]]*\((.*)$ ]]; do
            release_index+="${BASH_REMATCH[1]}:${BASH_REMATCH[3]}:$cur_method|"
            rest="${BASH_REMATCH[4]}"
          done
        done

        # Pass 2: resources created by this State (field initializer, or assignment to a declared field)
        for ((m=state_class_start+1; m<=state_class_end; m++)); do
          m_line="${lines[$m]}"
          m_line_num=$((m + 1))
          [[ "$m_line" =~ ^[[:space:]]*// ]] && continue
          at_field_level=false
          (( depth_before[m] == class_base + 1 )) && at_field_level=true

          # W01: Controllers
          for ctrl in "${controllers[@]}"; do
            if [[ "$m_line" =~ (^|[^A-Za-z0-9_])([A-Za-z0-9_]+)[[:space:]]*=[[:space:]]*(new[[:space:]]+)?$ctrl($|[^A-Za-z0-9_]) ]]; then
              var_name="${BASH_REMATCH[2]}"
              if [[ -n "$var_name" && "$var_name" != "new" ]] && state_owned "$var_name" "$at_field_level"; then
                where=$(released_where "$var_name" dispose)
                # shellcheck disable=SC2086
                if ! reachable_from_dispose $where; then
                  if ! is_suppressed "$m_line_num" "W01"; then
                    add_finding "$file" "$m_line_num" "CRITICAL" "W01" "$(release_msg "$var_name" "$ctrl" dispose "$where")"
                  fi
                fi
              fi
            fi
          done

          # W14: StreamController
          if [[ "$m_line" =~ (^|[^A-Za-z0-9_])([A-Za-z0-9_]+)[[:space:]]*=[[:space:]]*(new[[:space:]]+)?StreamController($|[^A-Za-z0-9_]) ]]; then
            var_name="${BASH_REMATCH[2]}"
            if [[ -n "$var_name" && "$var_name" != "new" ]] && state_owned "$var_name" "$at_field_level"; then
              where=$(released_where "$var_name" close)
              # shellcheck disable=SC2086
              if ! reachable_from_dispose $where; then
                if ! is_suppressed "$m_line_num" "W14"; then
                  add_finding "$file" "$m_line_num" "CRITICAL" "W14" "$(release_msg "$var_name" StreamController close "$where")"
                fi
              fi
            fi
          fi

          # W03: StreamSubscription
          re_listen='(^|[^A-Za-z0-9_])([A-Za-z0-9_]+)[[:space:]]*=[^;]*\.listen[[:space:]]*\('
          if [[ "$m_line" =~ $re_listen ]]; then
            var_name="${BASH_REMATCH[2]}"
            if [[ -n "$var_name" ]] && state_owned "$var_name" "$at_field_level"; then
              where=$(released_where "$var_name" cancel)
              # shellcheck disable=SC2086
              if ! reachable_from_dispose $where; then
                if ! is_suppressed "$m_line_num" "W03"; then
                  add_finding "$file" "$m_line_num" "CRITICAL" "W03" "$(release_msg "$var_name" StreamSubscription cancel "$where")"
                fi
              fi
            fi
          fi

          # W06: Timer
          if [[ "$m_line" =~ (^|[^A-Za-z0-9_])([A-Za-z0-9_]+)[[:space:]]*=[[:space:]]*Timer(\.periodic)?[[:space:]]*\( ]]; then
            var_name="${BASH_REMATCH[2]}"
            if [[ -n "$var_name" ]] && state_owned "$var_name" "$at_field_level"; then
              where=$(released_where "$var_name" cancel)
              # shellcheck disable=SC2086
              if ! reachable_from_dispose $where; then
                if ! is_suppressed "$m_line_num" "W06"; then
                  add_finding "$file" "$m_line_num" "CRITICAL" "W06" "$(release_msg "$var_name" Timer cancel "$where")"
                fi
              fi
            fi
          fi
        done

        # W21: SingleTickerProviderStateMixin vends exactly one Ticker.
        if [[ "$class_header" =~ (^|[^A-Za-z0-9_])SingleTickerProviderStateMixin($|[^A-Za-z0-9_]) ]]; then
          vsync_lines=""
          vsync_count=0
          for ((m=state_class_start+1; m<=state_class_end; m++)); do
            m_line="${lines[$m]}"
            [[ "$m_line" =~ ^[[:space:]]*// ]] && continue
            if [[ "$m_line" =~ (^|[^A-Za-z0-9_])vsync:[[:space:]]*this($|[^A-Za-z0-9_]) ]]; then
              vsync_count=$((vsync_count + 1))
              vsync_lines+="$((m + 1)) "
              if (( vsync_count == 2 )); then
                second_vsync_line=$((m + 1))
              fi
            fi
          done
          if (( vsync_count >= 2 )); then
            if ! is_suppressed "$second_vsync_line" "W21"; then
              add_finding "$file" "$second_vsync_line" "CRITICAL" "W21" "State mixes in SingleTickerProviderStateMixin but passes 'vsync: this' $vsync_count times (lines ${vsync_lines% }). The second Ticker throws 'multiple tickers were created' in debug and silently replaces the first in release. Use TickerProviderStateMixin."
            fi
          fi
        fi

        # W05: listen()/addListener() in didChangeDependencies() re-registers on every dependency change unless the previous registration is torn down in the same method.
        ddc_start=-1
        ddc_end=-1
        for ((m=state_class_start+1; m<=state_class_end; m++)); do
          if (( depth_before[m] == class_base + 1 )) && [[ "${lines[$m]}" =~ (^|[^A-Za-z0-9_])didChangeDependencies[[:space:]]*\( ]]; then
            ddc_start=$m
            ddc_end=$state_class_end
            for ((k=m; k<=state_class_end; k++)); do
              if (( k > m )) && (( depth_after[k] <= class_base + 1 )); then
                ddc_end=$k
                break
              fi
            done
            break
          fi
        done
        if (( ddc_start >= 0 )); then
          ddc_body=""
          for ((m=ddc_start; m<=ddc_end; m++)); do
            [[ "${lines[$m]}" =~ ^[[:space:]]*// ]] && continue
            ddc_body+="${lines[$m]}"$'\n'
          done
          # A run-once guard (if (!_done) { _done = true; ... } or if (_first) { _first = false; ... }) makes the method body execute once.
          ddc_once=false
          if [[ "$ddc_body" =~ if[[:space:]]*\([[:space:]]*\![[:space:]]*([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*\) ]]; then
            flag="${BASH_REMATCH[1]}"
            [[ "$ddc_body" =~ (^|[^A-Za-z0-9_])${flag}[[:space:]]*=[[:space:]]*true ]] && ddc_once=true
          fi
          if [[ "$ddc_body" =~ if[[:space:]]*\([[:space:]]*([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*\) ]]; then
            flag="${BASH_REMATCH[1]}"
            [[ "$ddc_body" =~ (^|[^A-Za-z0-9_])${flag}[[:space:]]*=[[:space:]]*false ]] && ddc_once=true
          fi
          [[ "$ddc_once" = true ]] && ddc_end=$((ddc_start - 1))
          for ((m=ddc_start; m<=ddc_end; m++)); do
            m_line="${lines[$m]}"
            m_line_num=$((m + 1))
            [[ "$m_line" =~ ^[[:space:]]*// ]] && continue
            re_listen='(^|[^A-Za-z0-9_])([A-Za-z0-9_]+)[[:space:]]*=[^;]*\.listen[[:space:]]*\('
            if [[ "$m_line" =~ $re_listen ]]; then
              var_name="${BASH_REMATCH[2]}"
              if [[ -n "$var_name" ]] && state_owned "$var_name" false; then
                re_cancel="(^|[^A-Za-z0-9_])$var_name(\?\.|!\.|\.)cancel[[:space:]]*\("
                re_null="(^|[^A-Za-z0-9_])${var_name}[[:space:]]*[!=]=[[:space:]]*null|null[[:space:]]*[!=]=[[:space:]]*${var_name}($|[^A-Za-z0-9_])"
                if ! [[ "$ddc_body" =~ $re_cancel ]] && ! [[ "$ddc_body" =~ $re_null ]]; then
                  if ! is_suppressed "$m_line_num" "W05"; then
                    add_finding "$file" "$m_line_num" "HIGH" "W05" "Subscription '$var_name' is opened in didChangeDependencies() without cancelling the previous one in the same method; didChangeDependencies() runs again on every dependency change, so the listener is registered repeatedly (static heuristic: cancel first, or use ??= / a null check)."
                  fi
                fi
              fi
            fi
            if [[ "$m_line" =~ \)[[:space:]]*\.addListener[[:space:]]*\( ]]; then
              # Receiver is a call result (context.read<T>().addListener, Listenable.merge([...]).addListener): nothing to pair a removeListener() with.
              if ! is_suppressed "$m_line_num" "W05"; then
                add_finding "$file" "$m_line_num" "HIGH" "W05" "addListener() is called on a call result in didChangeDependencies(); the previous listener cannot be removed because the receiver is not kept, and didChangeDependencies() runs again on every dependency change (static heuristic: keep the notifier in a field, remove the old listener, then add)."
              fi
            elif [[ "$m_line" =~ (^|[^A-Za-z0-9_])([A-Za-z0-9_.]+)\.addListener[[:space:]]*\( ]]; then
              recv="${BASH_REMATCH[2]}"
              recv_re=$(printf '%s' "$recv" | sed 's/\./\\./g')
              re_remove="(^|[^A-Za-z0-9_])$recv_re\.removeListener[[:space:]]*\("
              if ! [[ "$ddc_body" =~ $re_remove ]]; then
                if ! is_suppressed "$m_line_num" "W05"; then
                  add_finding "$file" "$m_line_num" "HIGH" "W05" "'$recv.addListener()' is called in didChangeDependencies() without a matching removeListener() in the same method; didChangeDependencies() runs again on every dependency change, so the listener is added repeatedly (static heuristic: remove the previous listener first)."
                fi
              fi
            fi
          done
        fi
      fi
    done
  fi

done <<< "$dart_files"

# 2. Check pubspec.yaml for Up-to-Date Linter Package
PUBSPEC_PATH="$TARGET_DIR/pubspec.yaml"
ANALYSIS_PATH="$TARGET_DIR/analysis_options.yaml"

has_linter=false
if [[ -f "$PUBSPEC_PATH" ]]; then
  if grep -Eqs '(flutter_lints|very_good_analysis|lints|solid_lints)' "$PUBSPEC_PATH"; then
    has_linter=true
  fi
fi
if [[ "$has_linter" = false && -f "$ANALYSIS_PATH" ]]; then
  if grep -Eqs '^[[:space:]]*include:[[:space:]]*' "$ANALYSIS_PATH"; then
    has_linter=true
  fi
fi

if [[ -f "$PUBSPEC_PATH" ]]; then
  if [[ "$has_linter" = false ]]; then
    add_finding "$PUBSPEC_PATH" "1" "MEDIUM" "LINT-01" "No standard linter package (flutter_lints, very_good_analysis, lints, solid_lints) or analysis_options.yaml include detected. Add a linter package to dev_dependencies."
  elif grep -Eqs 'flutter_lints:[[:space:]]*[\^~]?[0-3]\.' "$PUBSPEC_PATH"; then
    add_finding "$PUBSPEC_PATH" "1" "HIGH" "LINT-02" "Outdated flutter_lints version (legacy 1.x-3.x). Upgrade to a current release (e.g., ^5.0.0 or ^6.0.0) matching your Dart SDK."
  fi
fi

# 3. Check Native Privacy Manifest Flags (strictly conditioned on Firebase dependencies)
has_firebase_analytics=false
has_firebase_crashlytics=false
if [[ -f "$PUBSPEC_PATH" ]]; then
  if grep -Eqs '(^|[[:space:]])firebase_analytics:' "$PUBSPEC_PATH"; then
    has_firebase_analytics=true
  fi
  if grep -Eqs '(^|[[:space:]])firebase_crashlytics:' "$PUBSPEC_PATH"; then
    has_firebase_crashlytics=true
  fi
fi

ANDROID_MANIFEST="$TARGET_DIR/android/app/src/main/AndroidManifest.xml"
if [[ -f "$ANDROID_MANIFEST" ]]; then
  manifest_flat=$(tr '\r\n' ' ' < "$ANDROID_MANIFEST")
  if [[ "$has_firebase_analytics" = true ]]; then
    p1='<meta-data[^>]*android:name="firebase_analytics_collection_enabled"[^>]*android:value="false"'
    p1r='<meta-data[^>]*android:value="false"[^>]*android:name="firebase_analytics_collection_enabled"'
    if ! [[ "$manifest_flat" =~ $p1 ]] && ! [[ "$manifest_flat" =~ $p1r ]]; then
      add_finding "$ANDROID_MANIFEST" "1" "CRITICAL" "GDPR-01" "Missing native AndroidManifest default: firebase_analytics_collection_enabled must be false."
    fi
  fi
  if [[ "$has_firebase_crashlytics" = true ]]; then
    p2='<meta-data[^>]*android:name="firebase_crashlytics_collection_enabled"[^>]*android:value="false"'
    p2r='<meta-data[^>]*android:value="false"[^>]*android:name="firebase_crashlytics_collection_enabled"'
    if ! [[ "$manifest_flat" =~ $p2 ]] && ! [[ "$manifest_flat" =~ $p2r ]]; then
      add_finding "$ANDROID_MANIFEST" "1" "CRITICAL" "GDPR-02" "Missing native AndroidManifest default: firebase_crashlytics_collection_enabled must be false."
    fi
  fi
fi

IOS_PLIST="$TARGET_DIR/ios/Runner/Info.plist"
if [[ -f "$IOS_PLIST" ]]; then
  plist_flat=$(tr '\r\n' ' ' < "$IOS_PLIST")
  if [[ "$has_firebase_analytics" = true ]]; then
    p3='<key>FIREBASE_ANALYTICS_COLLECTION_ENABLED</key>[[:space:]]*<false[[:space:]]*/>'
    if ! [[ "$plist_flat" =~ $p3 ]]; then
      add_finding "$IOS_PLIST" "1" "CRITICAL" "GDPR-03" "Missing native Info.plist default: FIREBASE_ANALYTICS_COLLECTION_ENABLED must be <false/>."
    fi
  fi
  if [[ "$has_firebase_crashlytics" = true ]]; then
    p4='<key>FirebaseCrashlyticsCollectionEnabled</key>[[:space:]]*<false[[:space:]]*/>'
    if ! [[ "$plist_flat" =~ $p4 ]]; then
      add_finding "$IOS_PLIST" "1" "CRITICAL" "GDPR-04" "Missing native Info.plist default: FirebaseCrashlyticsCollectionEnabled must be <false/>."
    fi
  fi
fi

# 4. Output Findings
rule_desc() {
  case "$1" in
    K01) echo "BuildContext used after an await with no mounted guard in between" ;;
    W01) echo "Controller created by a State without dispose() reachable from dispose()" ;;
    W03) echo "StreamSubscription without cancel() reachable from dispose()" ;;
    W05) echo "listen()/addListener() in didChangeDependencies() without tearing down the previous registration" ;;
    W06) echo "Timer without cancel() reachable from dispose()" ;;
    W14) echo "StreamController without close() reachable from dispose()" ;;
    W21) echo "SingleTickerProviderStateMixin used for more than one Ticker" ;;
    P03) echo "Helper _buildX() method instead of a StatelessWidget" ;;
    P07) echo "Broad MediaQuery.of(context) dependency" ;;
    P12) echo "Future/Stream created inline in FutureBuilder/StreamBuilder inside build()" ;;
    P19) echo "shrinkWrap: true" ;;
    P21) echo "IntrinsicHeight/IntrinsicWidth speculative layout" ;;
    P26) echo "Opacity with a fractional value" ;;
    P27) echo "ClipRRect" ;;
    P32) echo "Paint or Path allocated inside build()/paint()" ;;
    LINT-01) echo "No linter package and no analysis_options.yaml include" ;;
    LINT-02) echo "Outdated flutter_lints" ;;
    GDPR-01) echo "AndroidManifest: firebase_analytics_collection_enabled not false" ;;
    GDPR-02) echo "AndroidManifest: firebase_crashlytics_collection_enabled not false" ;;
    GDPR-03) echo "Info.plist: FIREBASE_ANALYTICS_COLLECTION_ENABLED not false" ;;
    GDPR-04) echo "Info.plist: FirebaseCrashlyticsCollectionEnabled not false" ;;
    *) echo "$1" ;;
  esac
}
sarif_level() { case "$1" in CRITICAL) echo error ;; HIGH|MEDIUM) echo warning ;; *) echo note ;; esac; }

if [[ "$SARIF_MODE" = true ]]; then
  # SARIF 2.1.0 (GitHub code scanning): one run, rules = the trap ids that occurred, results in scan order.
  rule_ids=""
  for f in "${FINDINGS[@]+"${FINDINGS[@]}"}"; do
    IFS="|" read -r sev trap_id rel_file line msg <<< "$f"
    [[ "|$rule_ids" == *"|$trap_id|"* ]] || rule_ids+="$trap_id|"
  done
  # shellcheck disable=SC2016
  printf '{"version":"2.1.0","$schema":"https://json.schemastore.org/sarif-2.1.0.json","runs":[{"tool":{"driver":{"name":"flutter-ultimate","version":"%s","informationUri":"https://github.com/PawelSzymanski89/flutter-ultimate","rules":[' "$SCRIPT_VERSION"
  first=true
  IFS='|' read -r -a rule_arr <<< "${rule_ids%|}"
  for r in "${rule_arr[@]+"${rule_arr[@]}"}"; do
    [[ -z "$r" ]] && continue
    [[ "$first" = false ]] && printf ','
    first=false
    printf '{"id":"%s","shortDescription":{"text":"%s"}}' "$(json_escape "$r")" "$(json_escape "$(rule_desc "$r")")"
  done
  printf ']}},"results":['
  first=true
  for f in "${FINDINGS[@]+"${FINDINGS[@]}"}"; do
    IFS="|" read -r sev trap_id rel_file line msg <<< "$f"
    [[ "$first" = false ]] && printf ','
    first=false
    printf '{"ruleId":"%s","level":"%s","message":{"text":"%s"},"locations":[{"physicalLocation":{"artifactLocation":{"uri":"%s"},"region":{"startLine":%d}}}]}' \
      "$(json_escape "$trap_id")" "$(sarif_level "$sev")" "$(json_escape "$msg")" "$(json_escape "${URI_PREFIX:+$URI_PREFIX/}${rel_file//\\//}")" "$line"
  done
  printf ']}]}\n'
elif [[ "$JSON_MODE" = true ]]; then
  if (( ${#FINDINGS[@]} == 0 )); then
    echo "[]"
    exit 0
  fi
  echo "["
  first=true
  for f in "${FINDINGS[@]}"; do
    IFS="|" read -r sev trap_id rel_file line msg <<< "$f"
    [[ "$first" = false ]] && echo ","
    first=false
    esc_sev=$(json_escape "$sev")
    esc_trap=$(json_escape "$trap_id")
    esc_file=$(json_escape "$rel_file")
    esc_msg=$(json_escape "$msg")
    printf '  {"severity":"%s","trapId":"%s","file":"%s","line":%d,"message":"%s"}' \
      "$esc_sev" "$esc_trap" "$esc_file" "$line" "$esc_msg"
  done
  echo ""
  echo "]"
else
  echo "=================================================="
  echo " Flutter Ultimate Static Code Audit"
  echo " Target: $TARGET_DIR"
  echo "=================================================="

  if (( ${#FINDINGS[@]} == 0 )); then
    printf '\n[PASS] No findings from the heuristic rules (see README Limitations).\n'
    exit 0
  fi

  critical_cnt=0
  high_cnt=0
  medium_cnt=0
  low_cnt=0

  for f in "${FINDINGS[@]}"; do
    IFS="|" read -r sev trap_id rel_file line msg <<< "$f"
    case "$sev" in
      CRITICAL) critical_cnt=$((critical_cnt + 1)) ;;
      HIGH) high_cnt=$((high_cnt + 1)) ;;
      MEDIUM) medium_cnt=$((medium_cnt + 1)) ;;
      LOW) low_cnt=$((low_cnt + 1)) ;;
    esac
    echo "[$sev] $trap_id in $rel_file:$line"
    echo "       $msg"
  done

  echo "--------------------------------------------------"
  echo " Audit Summary: $critical_cnt Critical, $high_cnt High, $medium_cnt Medium, $low_cnt Low"
  echo "--------------------------------------------------"
fi

# Exit code: 1 when any finding is at or above --fail-on (default CRITICAL); --strict fails on any finding.
sev_rank() { case "$1" in CRITICAL) echo 4 ;; HIGH) echo 3 ;; MEDIUM) echo 2 ;; LOW) echo 1 ;; *) echo 0 ;; esac; }
threshold=$(sev_rank "$FAIL_ON")
[[ "$STRICT_MODE" = true ]] && threshold=1
fail=false
if (( ${#FINDINGS[@]} > 0 )); then
  for f in "${FINDINGS[@]}"; do
    if (( $(sev_rank "${f%%|*}") >= threshold )); then
      fail=true
      break
    fi
  done
fi
if [[ "$fail" = true ]]; then
  exit 1
fi
exit 0
