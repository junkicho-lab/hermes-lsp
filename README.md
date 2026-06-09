# hermes-lsp

옵시디언 볼트 [`hermes-vault`](https://github.com/junkicho-lab/hermes-vault)를 위한 **지식 언어 서버(Knowledge Language Server)**.

편집 표면은 옵시디언이 그대로 맡고, 이 앱은 **지능 백엔드**가 된다 — 쓰는 중에 관련 노트 자동완성, 중복·모순·끊긴 링크 진단, 개념 리팩터를 제공한다. IDE를 IDE로 만드는 "언어 서버" 층을 지식 코드베이스에 가져오는 것이 목표.

## 아키텍처 (요약)
- **로컬 단일 머신**: Rails 서버 · 옵시디언 · 볼트가 같은 머신. 락(`vault-lock.sh`) 공유.
- **MD = 진실 원천**, Postgres = 파생 인덱스(미러). git pull 없이 파일 직독 재인덱싱.
- **전송**: localhost JSON API(LSP 메서드 모양). 클라이언트 = 옵시디언 플러그인.
- **임베딩**: 로컬 모델(`informers` 다국어 MiniLM, 384d — Ollama/Voyage로 교체 가능), 어댑터식.
- **빌드/정제(ingest·lint)**: 에이전트(Claude Code/Hermes)가 유지. 앱은 캡처 단자 + 지능 레이어.

## 단계
1. ✅ **인덱스/미러** — 볼트 MD → Postgres+pgvector ([docs/01-index-spec.md](docs/01-index-spec.md))
2. ✅ **능력 API** — completion·diagnostics·references·search·health (LSP 메서드)
3. ✅ **옵시디언 플러그인** — `;;` 의미 자동완성, 진단 패널, 의미 검색 ([obsidian-plugin/](obsidian-plugin/))
4. ⬜ 캡처 단자 + 예약 ingest
5. ⬜ 모순 감지 · 리팩터 codeAction

## 스택
Rails 8 · PostgreSQL + pgvector(neighbor) · Solid Queue · 로컬 임베딩(informers)

## 🔗 관련 프로젝트
- **[hermes-vault](https://github.com/junkicho-lab/hermes-vault)** — 이 서버가 인덱싱·서비스하는 PKM 볼트(데이터 + 운영 규칙). Hermes식 Raw→Wiki 지식관리.
