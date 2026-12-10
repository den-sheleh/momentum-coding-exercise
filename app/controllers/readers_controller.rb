class ReadersController < ApplicationController
  def index
    @readers = Reader.order(:card_number).page(page)
  end

  def show
    @reader = Reader.find_by!(card_number: params[:card_number])
    @borrowings = @reader.borrowings.active.includes(:book).order(:due_on)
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
