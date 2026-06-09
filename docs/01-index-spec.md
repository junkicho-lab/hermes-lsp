# 1단계 스펙 — 인덱스 / 미러 (지식 언어 서버의 뇌)

> hermes-lsp: 옵시디언 볼트(`hermes-vault`)를 위한 **지식 언어 서버**. 1단계는 HTTP API 이전의 **인덱스 레이어**만 만든다 — 볼트 MD를 Postgres + pgvector로 미러링해, 2단계의 완성·진단·참조·리팩터가 즉시 질의할 기반을 깐다.

## 0. 범위

**포함 (1단계)**
- 볼트 MD(`canonical/`, `inbox/`) 파싱 → Postgres 미러
- frontmatter → 컬럼/JSONB, 본문, **위키링크 그래프**
- **로컬 임베딩**(pgvector) + FTS
- 증분 재인덱싱(content_hash), 링크 해석(파일명/alias/제목)
- 읽기 전용 → **락 불필요** (우리 락 규약: read=no lock)

**비포함 (2단계 이후)**
- HTTP API(LSP 메서드), 옵시디언 플러그인, 캡처 쓰기, 예약 ingest, 모순/리팩터

## 1. 스택
- Rails 8 · PostgreSQL 16+ · **pgvector**(HNSW) · Solid Queue
- 임베딩: **로컬** — 기본 Ollama `nomic-embed-text`(768d), 무데몬 대안 `informers` gem + MiniLM(384d)
- 파싱: `front_matter_parser` gem
- 어댑터 경계로 임베딩 제공자 교체 가능(로컬 → 추후 Voyage 승급)

## 2. 데이터 모델

```
raw_items (inbox)            notes (canonical)            note_links (그래프)
  path, title, source_*       path, slug, title             source_note_id ─┐
  body, content_hash          area, trust_tier, origin       target_text     │
  status (captured/ingested)  frontmatter(jsonb), body        target_note_id ─┘ (nullable=끊김)
  ingested_note_ids[]         embedding vector(768)           display_text, is_proposal
                              tsv, content_hash               resolved(bool)
```

### notes (canonical = Wiki)
| 컬럼 | 타입 | 비고 |
|------|------|------|
| `id` | bigint PK | |
| `path` | text unique | `canonical/위키는-내-사업-필터다.md` |
| `slug` | text index | 파일명(확장자 제외) — 링크 해석 키 |
| `title` | text | 본문 첫 `# H1` (없으면 frontmatter title→파일명) |
| `area` | text(enum) null | `전략-인사이트`/`콘텐츠-아이디어`/`방법론-노하우`/`학습-이론` |
| `trust_tier` | int | 1/2/3 |
| `origin` | text(enum) | external/internal |
| `source_type`,`source_key`,`captured_at`,`produced_at`,`agent`,`model`,`session`,`produced_by_task` | | frontmatter 승계 |
| `aliases` | text[] | 띄어쓰기 링크 해석용 |
| `frontmatter` | jsonb | 원본 전체(유연성) |
| `body` | text | frontmatter 제외 본문 |
| `content_hash` | text | sha256(file) — 증분 |
| `embedding` | vector(768) | `title + "\n" + body` 임베딩 |
| `tsv` | tsvector | FTS(생성 컬럼) |
| `indexed_at` | timestamptz | |

### note_links (위키링크 그래프)
| 컬럼 | 타입 | 비고 |
|------|------|------|
| `source_note_id` | FK notes | |
| `target_text` | text | `[[...]]` 내부(`|` 앞), 정규화 |
| `target_note_id` | FK notes null | 해석 실패 시 null = **끊긴 링크** |
| `display_text` | text null | `|` 뒤 표시명 |
| `is_proposal` | bool | 뒤에 `(제안)` 있으면 true |
| `resolved` | bool | target_note_id 존재 여부 |

### raw_items (inbox = Raw)
| 컬럼 | 비고 |
|------|------|
| `path`,`title`,`source_type`,`source_key`,`captured_at`,`trust_tier`,`origin`,`body`,`content_hash` | inbox frontmatter |
| `status` | `ingested` ⟺ 어떤 note.source == 이 path |
| `ingested_note_ids` | bigint[] |

> 1단계 임베딩은 **canonical만**(LSP 지능 대상). inbox 임베딩은 캡처-중복감지가 필요한 단계에서 추가.

## 3. 파싱 파이프라인

```
walk(VAULT_PATH/{canonical,inbox}/**.md)   # .vault.lock·.obsidian·점폴더 skip
 └ 파일별:
    1. content_hash 계산 → 기존과 같으면 SKIP(증분)
    2. frontmatter/body 분리 (front_matter_parser)
    3. title = 첫 H1 (fallback: fm.title → 파일명)
    4. 위키링크 추출: /\[\[([^\]]+)\]\]/
        - ★ 인라인 코드(`...`)·코드펜스(```) 안의 [[..]]는 제외 (백틱 예시는 링크 아님)
        - '|' 분리 → display, 뒤 '(제안)' → is_proposal, target_text 정규화
    5. 임베딩 생성(canonical) → upsert notes + note_links(기존 링크 교체)
 └ 전체 후처리: 링크 해석 패스
    target_text 를 slug → aliases → title 순으로 매칭 → target_note_id/resolved 채움
```

**해석 규칙**: `[[위키는-내-사업-필터다]]`=slug 매칭, `[[inbox 캡처 규칙]]`=aliases 매칭, `[[파일명|표시]]`=slug+display. 매칭 실패 & is_proposal=false → 끊긴 링크.

## 4. 임베딩 어댑터

```ruby
# 인터페이스
module Embeddings
  def self.embed(text) -> Array<Float>   # dim = EMBEDDING_DIM
  def self.embed_batch(texts) -> Array<Array<Float>>
end
```
- **기본**: `Ollama` — `POST {OLLAMA_URL}/api/embeddings {model, prompt}` (nomic-embed-text, 768d)
- **무데몬 대안**: `Informers`(ONNX, all-MiniLM-L6-v2, 384d) — 순수 Ruby
- content_hash 기준 캐시 → 변경 노트만 재임베딩. 배치 처리.
- ⚠️ 차원(`EMBEDDING_DIM`)이 pgvector 컬럼과 일치해야 함. 제공자 교체 = 컬럼 dim 변경 + 전체 재임베딩.

## 5. 인덱스 (pgvector + FTS)
```sql
CREATE EXTENSION IF NOT EXISTS vector;
-- 의미 검색(코사인) — ANN
CREATE INDEX ON notes USING hnsw (embedding vector_cosine_ops);
-- 키워드
CREATE INDEX ON notes USING gin (tsv);
-- 그래프/조회
CREATE INDEX ON notes (slug);
CREATE INDEX ON notes (area);
CREATE INDEX ON note_links (target_note_id);
CREATE INDEX ON note_links (source_note_id);
```

## 6. 잡 / 진입점
- `rake vault:reindex` — 전체 스캔(초기). **1단계의 유일한 진입점.**
- `ReindexAllJob` / `ReindexFileJob(path)` — Solid Queue. 후자는 2단계 파일워처(listen gem)용 예약.
- 읽기 전용 → 볼트 락 미사용.

## 7. 인덱스가 떠받칠 질의 (2단계 호환성 — 스키마 검증용)
| 능력(2단계) | 질의 |
|------|------|
| `completion` 링크 제안 | `ORDER BY embedding <=> :q LIMIT k` (+ area 필터) |
| 중복 감지 | 노트 간 코사인 유사도 > τ |
| 끊긴 링크 진단 | `note_links WHERE resolved=false AND NOT is_proposal` |
| 백링크/참조 | `note_links WHERE target_note_id=:id` + 벡터 이웃 |
| 검색 | FTS(tsv) + 벡터 하이브리드 |
| 미정제 Raw | `raw_items WHERE status='captured'` |

## 8. 설정 (env)
```
VAULT_PATH=/Users/woodncarpenter/test-vault
INDEX_INCLUDE=canonical,inbox
EMBEDDING_PROVIDER=ollama         # | informers
EMBEDDING_MODEL=nomic-embed-text
EMBEDDING_DIM=768
OLLAMA_URL=http://localhost:11434
```

## 9. 완료 기준 (Acceptance) — 현재 볼트로 자가검증
`rake vault:reindex` 후 콘솔에서:
- ✅ `notes` 12행, `area` 12/12 채워짐 (방법론-노하우 6·학습-이론 4·전략-인사이트 2)
- ✅ `note_links` 끊긴 링크(resolved=false, is_proposal=false) **0건** — 우리가 /lint로 검증한 상태 재현
- ✅ alias 해석 동작(`[[inbox 캡처 규칙]]` → `inbox-캡처-규칙.md`), 백틱 속 `[[링크]]` 제외
- ✅ `raw_items` 3행, 전부 `status=ingested`(test-001/002·옵시디언)
- ✅ 모든 `embedding` not null, HNSW 인덱스 존재
- ✅ 샘플 의미검색: "정보 필터링" 질의 → `위키는-내-사업-필터다` 상위
- ✅ 증분: 무변경 재실행 시 재임베딩 0 (content_hash skip)

> 즉 인덱스는 우리가 손으로 검증한 볼트 상태(끊긴 링크 0·area 100%·미정제 0)를 **자동으로 재현**해야 한다. 이게 1단계의 진실성 증명이다.

## 10. 2단계 핸드오프
이 인덱스 위에 **localhost JSON API**(LSP 메서드 모양: completion·diagnostics·references·hover)를 얹고, 옵시디언 플러그인이 호출한다. 캡처 단자·예약 ingest는 쓰기 경로라 `vault-lock.sh` 획득 후 동작.
