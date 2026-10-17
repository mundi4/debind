# `CLAUDE.md`에 넣을 변경 (초안)

> 상태: **초안. 아무것도 반영하지 않았다.** A는 `.zzz` 이동과 함께, B~D는 이슈 체계를 구현할 때 반영한다.
> 행 번호는 2026-10-17의 `CLAUDE.md` 기준이다.
>
> 쓴 세션: `debind-13` (세션 ID `session_01VeLHQ6CpspVBwcwaTg34wf`, 클라우드 세션).

## A. `.zzz` 위치 (308–309행)

`.zzz`의 실제 폴더를 `C:\Users\mundi4\source\repos\debind-zzz`로 옮긴 뒤에 넣는다. 근거가 된 측정은
`tracking-defects-as-issue-files.md` 1절에 있다.

지금:

```markdown
- `.zzz/` is gitignored and holds only small temporary items. A defect goes to `need-fixing.md`;
  anything else noticed but not done is one; when it closes, it is deleted.
```

지금 문장은 결함 목록이 `.zzz` 안에 있는 것처럼 읽히지만, `need-fixing.md`는 커밋된 `devdocs/working/` 문서다.
그래서 결함 이야기는 이 항목에서 빼고 B의 새 항목이 맡는다.

바꾼 뒤 (B까지 반영한 모양):

```markdown
- `.zzz/` is gitignored and holds only scratch material for work in progress: a dump, a
  measurement, a draft. It is deleted when no longer needed. Something to fix or to do later is
  not scratch material; it is an issue (see Issues above).
  **The files live in `C:\Users\mundi4\source\repos\debind-zzz`, outside the repo, and every read,
  write and search goes to that absolute path.** The `.zzz` in a worktree is a symlink chained
  through the main worktree's, there so the owner can open the files in VS Code. From a worktree
  session a write through it is refused, because the path passes through the main checkout, and a
  search not given the absolute path skips the folder (gitignored, and a symlink). A `.zzz/...`
  citation committed on or after 2026-10-12 means the same file under the absolute path. Cloud
  sessions cannot reach it.
```

"2026-10-12 이후"를 붙인 까닭: 312행의 "그 전에 커밋된 `.zzz/...` 인용은 `debind-notes/...`"는 그대로 남는다. 날짜
없이 쓰면 옛 인용에 답이 둘이 된다(리뷰 지적).

이슈 체계보다 `.zzz` 이동을 먼저 하면 첫 두 줄은 옛 문장을 그대로 두고, 굵은 글씨부터만 덧붙인다.

## B. 이슈 (Repo conventions 목록, `.zzz` 항목 바로 위에 새 항목)

```markdown
- **Issues** are files under `devdocs/issues/`, filed, cited and closed as
  `filing-and-closing-an-issue.md` says, through the `issue:*` commands. The open ones are printed
  into every session at start. When I say "21번" or `!21`, I mean `devdocs/issues/*/0021_*.md`.
```

열린 이슈 목록은 `CLAUDE.md`가 import하지 않는다. 목록 파일이 없고, 세션 시작 훅이 출력한다(계획 3절 4단계).

## C. `devdocs/`의 파일 종류 (Repo conventions의 `devdocs/` 항목)

두 곳을 고친다. 하나만 고치면 "세 종류"와 "넷째 종류"가 한 문서에 같이 남는다(리뷰 지적).

첫째, 항목 첫 줄의 "`devdocs/` holds three kinds of file"을 "four kinds"로 바꾼다.

둘째, "Meta documents" 아래에 새 항목을 넣는다.

```markdown
  - **Issues are a fourth kind, in `devdocs/issues/`.** One file per issue, no status header: the
    folder (`open/`, `closed/`) is the status, and a closed one goes to `closed/`, not `legacy/`.
    The number at the front of the name is what keeps two of them from sharing a name.
```

## D. `need-fixing.md`를 가리키는 다른 곳

`need-fixing.md`는 지우지 않고 `legacy/`로 옮긴다(계획 2-2절). 문서는 이름으로 인용하므로, 옮겨도
`tests/sanitize_spec.lua`, `0-IDEAS.md`, `0-DIARY.md`, legacy 문서들의 인용은 그대로 산다. 고칠 곳은 "결함은
`need-fixing.md`로"라고 지시하는 문장뿐이다. 2026-10-17 기준으로 `CLAUDE.md`에서는 308행(A가 덮음) 하나다. 저장소
전체는 구현할 때 `grep -rn need-fixing`으로 다시 찾는다.
