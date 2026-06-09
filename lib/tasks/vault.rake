namespace :vault do
  desc "볼트 MD를 Postgres 인덱스로 미러링 (읽기 전용, 증분)"
  task reindex: :environment do
    t0 = Time.current
    puts "▶ reindex 시작 — VAULT_PATH=#{ENV.fetch('VAULT_PATH', File.expand_path('~/test-vault'))}"
    stats = Reindexer.new.run
    puts "✅ 완료 (#{(Time.current - t0).round(1)}s)"
    stats.each { |k, v| puts format("   %-16s %s", k, v) }
  end
end
