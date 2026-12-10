class BorrowingsController < ApplicationController
  before_action :set_book

  def create
    reader = Reader.find_by!(card_number: params.expect(:card_number))
    @borrowing = @book.borrow!(reader)
    render :show, status: :created
  end

  def destroy
    @borrowing = @book.return!
    render :show
  end

  private
    def set_book
      @book = Book.kept.find_by!(serial_number: params[:book_serial_number])
    end
end
