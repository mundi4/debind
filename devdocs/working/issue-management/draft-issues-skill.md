> 상태: **초안. 구현 전이다.** 구현하면 아래 `---` 다음 부분이 `.claude/skills/issues/SKILL.md`가 된다.
> 규칙을 여기 요약하지 않는다. 요약이 있으면 원본이 둘이 되고, 한쪽만 고쳐지는 순간 어긋난다.
> 안내문을 이름이 아니라 경로로 적은 것은, 스킬은 그 파일을 실제로 열어야 하기 때문이다(`testing` 스킬과 같다).
>
> 쓴 세션: `debind-13` (세션 ID `session_01VeLHQ6CpspVBwcwaTg34wf`, 클라우드 세션).

---

```markdown
---
name: issues
description: How defects and not-done items are filed, cited and closed in this repo. Load this before filing or closing an issue under devdocs/issues/ or citing one. Triggers - finding a defect outside the current task's scope, noticing something worth doing later, fixing or dropping an open issue, and the owner naming an issue by number ("21번", "!21").
---

Read `devdocs/filing-and-closing-an-issue.md` before doing any of these. The rules are there and
nowhere else; the `issue:*` commands and `npm run check` enforce most of them.

- The owner's "21번" or `!21` means `devdocs/issues/*/0021_*.md`.
- File with `npm run issue:new`, close with `npm run issue:close`. Do not create, number or move an
  issue file by hand. In a cloud session you create or close the GitHub issue yourself, as the page
  says; `--number` takes only a number GitHub gave, never one you pick.
```
