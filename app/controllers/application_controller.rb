class ApplicationController < ActionController::API
  rescue_from ActiveRecord::RecordNotFound do |error|
    render json: { error: "#{error.model} not found" }, status: :not_found
  end

  rescue_from ActionController::ParameterMissing do |error|
    render json: { error: error.message }, status: :bad_request
  end

  rescue_from ConflictError do |error|
    render json: { error: error.message }, status: :conflict
  end

  private
    def render_invalid(record)
      render json: { errors: record.errors.to_hash }, status: :unprocessable_content
    end
end
