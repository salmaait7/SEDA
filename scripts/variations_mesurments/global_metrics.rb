#!/usr/bin/env ruby
require "csv"
require "fileutils"

FileUtils.mkdir_p("results")

def mean_std(values)
  return [nil, nil] if values.empty?

  mean = values.sum.to_f / values.size
  variance = values.sum { |value| (value - mean)**2 } / values.size

  [mean, Math.sqrt(variance)]
end

def parse_times_ps(value)
  value.to_s
       .scan(/[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?/)
       .map { |time| Float(time) * 1000.0 }
end

targets = ARGV.map(&:downcase)

dirs = Dir.glob("results/*/*/clean/activity/clean")
          .select do |dir|
            targets.empty? || targets.include?(dir.split("/").at(2).downcase)
          end
          .sort

abort "Aucun dossier circuit trouvé." if dirs.empty?

rows = []

dirs.each do |dir|
  _, family, circuit = dir.split("/")

  puts "\n>>> #{circuit} (#{family})"

  %w[00 05 10 15 20].each do |margin|
    files = Dir.glob("#{dir}/margin_#{margin}/*.csv").sort
    next if files.empty?

    num_runs = files.size
    counts_by_output = Hash.new { |hash, key| hash[key] = [] }
    times_by_output = Hash.new { |hash, key| hash[key] = [] }

    files.each do |file|
      CSV.foreach(file, headers: true) do |row|
        output = row["signal"].to_s.strip
        output = row["wire"].to_s.strip if output.empty?
        next if output.empty?

        times_ps = parse_times_ps(row["transition_times"])

        counts_by_output[output] << times_ps.size
        times_by_output[output].concat(times_ps)
      end
    end

    counts_by_output.keys.sort.each do |output|
      counts = counts_by_output[output]
      times_ps = times_by_output[output]

      cycles_per_run = counts.size.to_f / num_runs
      trans_per_run = times_ps.size.to_f / num_runs

      min_count = counts.min
      max_count = counts.max

      count_mean, count_std = mean_std(counts)
      position_mean_ps, position_std_ps = mean_std(times_ps)

      position_text =
        if times_ps.empty?
          "aucune transition"
        else
          format(
            "Position cycle: %.2f ps | Écart-type: %.2f ps",
            position_mean_ps,
            position_std_ps
          )
        end

      puts format(
        "(±%d%% | %d runs) | Sortie: %s | Cycles/run: %.1f | Trans/run: %.1f | Min: %d | Max: %d | Trans: %.3f ± %.3f | %s",
        margin.to_i,
        num_runs,
        output,
        cycles_per_run,
        trans_per_run,
        min_count,
        max_count,
        count_mean,
        count_std,
        position_text
      )

      rows << [
        circuit,
        family,
        margin.to_i,
        num_runs,
        output,
        cycles_per_run.round(1),
        trans_per_run.round(1),
        min_count,
        max_count,
        count_mean.round(3),
        count_std.round(3),
        position_mean_ps&.round(2),
        position_std_ps&.round(2)
      ]
    end
  end
end

output_path = "results/global_results.csv"

CSV.open(output_path, "w") do |csv|
  csv << %w[
    circuit family margin_pct num_runs output
    active_cycles_per_run transitions_per_run
    trans_min trans_max trans_mean trans_std
    pos_mean_ps pos_std_ps
  ]

  rows.each { |row| csv << row }
end

puts "\nCSV généré : #{output_path}"
