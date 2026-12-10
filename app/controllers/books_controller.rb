class BooksController < ApplicationController
  before_action :set_book, only: %i[show destroy]

  def index
    @books = Book.kept.includes(current_borrowing: :reader).order(:serial_number).page(page)
  end

  def show
    @borrowings = @book.borrowings.includes(:reader).order(borrowed_at: :desc).page(page)
  end

  def create
    @book = Book.new(book_params)

    if @book.save
      render :create, status: :created
    else
      render_invalid @book
    end
  end

  def destroy
    @book.soft_delete!
    head :no_content
  end

  private
    def set_book
      @book = Book.kept.find_by!(serial_number: params[:serial_number])
    end

    def book_params
      params.expect(book: %i[serial_number title author])
    end
end
