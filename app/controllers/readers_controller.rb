class ReadersController < ApplicationController
  def index
    @readers = Reader.order(:card_number)
  end

  def create
    @reader = Reader.new(reader_params)

    if @reader.save
      render :create, status: :created
    else
      render_invalid @reader
    end
  end

  private
    def reader_params
      params.expect(reader: %i[card_number name email])
    end
end
