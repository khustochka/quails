# frozen_string_literal: true

module Lifelist
  class Count < Base
    def bare_relation
      base.select("species_id, COUNT(DISTINCT observations.id) AS obs_count").group(:species_id)
    end

    # Ties in count fall back to taxonomic order, sorted in Ruby rather than
    # joining species into the grouped query.
    def load_records
      bare_relation.preload(:species).to_a
        .sort_by { |rec| [-rec.obs_count, rec.species.index_num] }
    end

    def secondary_observations
      bare_relation.to_a
    end
  end
end
