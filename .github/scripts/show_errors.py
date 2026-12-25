"""앱 만들기 기록에서 오류 줄만 모아 작업 화면에 적는다 (로그인하지 않아도 까닭을 볼 수 있게).

    python3 .github/scripts/show_errors.py <기록 파일> <저장소 폴더>
"""
import re
import sys

ERROR = re.compile(r"(\.swift:\d+(:\d+)?: error: )|(^error: )|(: fatal error)|(Fatal error)")

root = sys.argv[2].rstrip("/") + "/"
found = []
with open(sys.argv[1], encoding="utf-8", errors="replace") as log:
    for line in log:
        text = line.strip().replace(root, "")
        if ERROR.search(line) and text not in found:
            found.append(text)

for start in range(0, min(len(found), 80), 10):
    body = "\n".join(found[start:start + 10])
    print("::error::" + body.replace("%", "%25").replace("\n", "%0A"))
