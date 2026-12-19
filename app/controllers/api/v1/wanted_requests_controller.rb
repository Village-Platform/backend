module Api
  module V1
    # طلبات الشراء والإيجار: what residents are looking for in the real estate section.
    class WantedRequestsController < BaseController
      before_action :authenticate_user!, only: %i[create contact]

      # GET /wanted_requests?category_id=&sub_type=&deal_type=  (newest first)
      def index
        scope = WantedRequest.visible.includes(*WantedRequest::SERIALIZER_INCLUDES).latest_first
        filters = Listings::Filter.normalize(params.permit(:category_id, :sub_type))
        scope = scope.where(category_id: Listings::Filter.category_ids(filters["category_id"])) if filters["category_id"]
        scope = scope.joins(:category).where(category: { key: Listings::Filter.split(filters["sub_type"]) }) if filters["sub_type"]
        if params[:deal_type].present?
          raise ActionController::ParameterMissing, :deal_type unless WantedRequest.deal_types.key?(params[:deal_type])

          scope = scope.where(deal_type: params[:deal_type])
        end

        records, meta = paginate(scope)
        render_collection(records, meta, WantedRequestSerializer, user: current_user)
      end

      def show
        request = policy_scope(WantedRequest).includes(*WantedRequest::SERIALIZER_INCLUDES).find(params[:id])
        render_record(request, WantedRequestSerializer, user: current_user)
      end

      # Always pending review (WantedRequests::Create). wanted_request[area_min] / [area_max] are in
      # wanted_request[area_unit]: m2 (default) or qirat.
      def create
        authorize WantedRequest
        request = WantedRequests::Create.call(owner: current_user, attributes: request_attributes, specs: attributes_param)
        render_record(request, WantedRequestSerializer, status: :created, user: current_user)
      end

      # "عندي اللي بيدوّر عليه": the requester's phone and a WhatsApp link with a message about the
      # request, for signed-in users other than the requester.
      def contact
        request = WantedRequest.visible.find(params[:id])
        authorize request, :contact?
        contact = MarketListingDetailsSerializer.contact(request.owner.phone)
        text = I18n.t("wanted_requests.whatsapp_message", title: request.title)
        render json: { data: contact.merge(whatsapp_link: "#{contact[:whatsapp_link]}?text=#{ERB::Util.url_encode(text)}",
                                           message: text, first_name: request.owner.first_name) }
      end

      private

      def request_attributes
        permitted = params.require(:wanted_request).permit(:category_id, :deal_type, :title, :details, :budget_max,
                                                           :area_min, :area_max, :area_unit)
        unit = permitted.delete(:area_unit).presence || "m2"
        raise ActionController::ParameterMissing, :area_unit unless Listings::Filter::AREA_UNITS.include?(unit)

        %i[ area_min area_max ].each do |key|
          value = permitted.delete(key)
          next if value.blank?

          number = area_number(key, value)
          permitted[:"#{key}_m2"] = unit == "qirat" ? RealEstate::Area.qirat_to_m2(number) : number
        end
        permitted
      end

      def area_number(key, value)
        BigDecimal(ArabicText.latin_digits(value.to_s))
      rescue ArgumentError
        raise ActionController::ParameterMissing, key
      end

      # Checked key by key against the sub-type's definitions (RealEstate::Specs), never mass-assigned.
      def attributes_param
        value = params.dig(:wanted_request, :attributes)
        value.respond_to?(:to_unsafe_h) ? value.to_unsafe_h : nil
      end
    end
  end
end
