# 로컬 임베딩 어댑터 (informers / MiniLM, 384d). 추후 Voyage 등으로 교체 가능.
module Embeddings
  # 다국어 384d (한국어 포함). all-MiniLM은 영어 중심이라 한국어 품질 저하 → 교체.
  MODEL_ID = ENV.fetch("EMBEDDING_MODEL", "Xenova/paraphrase-multilingual-MiniLM-L12-v2")
  DIM      = Integer(ENV.fetch("EMBEDDING_DIM", 384))

  class << self
    def model
      @model ||= Informers.pipeline("embedding", MODEL_ID)
    end

    def embed(text)
      embed_batch([text]).first
    end

    # 정규화된 mean-pooled 임베딩 배열 반환
    def embed_batch(texts)
      vecs = model.(Array(texts).map(&:to_s))
      vecs.first.is_a?(Array) ? vecs : [vecs]
    end
  end
end
