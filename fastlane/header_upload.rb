# Puts the App Store header image on an App Store version, with the App Asset Library endpoints of the
# App Store Connect API (4.5.1 or later). fastlane cannot upload creative assets, so the requests are sent
# from here, signed with Spaceship's API key token. Used by the `header` lane. It submits nothing for review.
#
# https://developer.apple.com/documentation/appstoreconnectapi/uploading-and-managing-image-assets
# https://developer.apple.com/documentation/appstoreconnectapi/placing-assets-on-your-app-store-surfaces
# https://developer.apple.com/documentation/appstoreconnectapi/discovering-asset-specifications
require "digest"
require "json"
require "net/http"
require "uri"

class HeaderUpload
  class Error < StandardError; end

  API = "https://api.appstoreconnect.apple.com"
  IMAGE_PATH = "fastlane/creative/en-US/header.png"
  LOCALE = "en-US"
  WIDTH = 5244
  HEIGHT = 2950
  # The second one is the API's form of "Use header asset in search results": the same image in both places.
  PLACEMENT_TYPES = ["PRODUCT_PAGE_HEADER_ASSET", "APP_STORE_SEARCH_RESULTS_ASSET"].freeze
  CATEGORY = "CREATIVE_ASSETS"
  # Placement platforms that belong to an iOS App Store version.
  PLATFORMS = ["IPHONE_APP_STORE", "IPAD_APP_STORE", "ANY"].freeze
  EDITABLE_STATES = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"].freeze
  # Asset states after successful processing.
  PROCESSED_STATES = ["COMPLETE", "PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "WAITING_FOR_REVIEW", "IN_REVIEW", "ACCEPTED", "APPROVED"].freeze
  PROCESSING_TIMEOUT = 600
  POLL_INTERVAL = 10

  # token: a Spaceship::ConnectAPI::Token. log: called with each progress message.
  # transport: (method, url, headers, body) -> [status, body], replaceable to run without App Store Connect.
  def initialize(root:, bundle_id:, version:, token:, log:, transport: nil)
    @image_path = File.join(root, IMAGE_PATH)
    @bundle_id = bundle_id
    @version = version
    @token = token
    @log = log
    @transport = transport || method(:send_request)
  end

  def run
    bytes = read_image
    app_id = find_app
    localization_id = find_localization(find_version(app_id))
    spec_ids, targets = find_targets(bytes.bytesize)
    image_id = find_or_upload_image(app_id, bytes, spec_ids)
    place(localization_id, image_id, targets)
  end

  private

  # Checks the file before any request: a 5244x2950 PNG without alpha.
  def read_image
    raise Error, "#{IMAGE_PATH} is missing" unless File.file?(@image_path)

    bytes = File.binread(@image_path)
    raise Error, "#{IMAGE_PATH} is not a PNG" unless bytes.start_with?("\x89PNG\r\n\x1A\n".b)

    width, height = bytes.byteslice(16, 8).unpack("NN")
    raise Error, "#{IMAGE_PATH} is #{width}x#{height}, not #{WIDTH}x#{HEIGHT}" unless [width, height] == [WIDTH, HEIGHT]
    # PNG color types 4 and 6 have an alpha channel; a tRNS chunk adds transparency to the others.
    raise Error, "#{IMAGE_PATH} has transparency" if [4, 6].include?(bytes.getbyte(25)) || bytes.include?("tRNS".b)

    bytes
  end

  def find_app
    apps = get_all("/v1/apps", "filter[bundleId]" => @bundle_id)
    app = apps.find { |item| item.dig("attributes", "bundleId") == @bundle_id }
    raise Error, "No app with bundle id #{@bundle_id} on App Store Connect" if app.nil?

    app.fetch("id")
  end

  def find_version(app_id)
    versions = get_all("/v1/apps/#{app_id}/appStoreVersions", "filter[platform]" => "IOS", "filter[versionString]" => @version)
    version = versions.find { |item| item.dig("attributes", "versionString") == @version }
    raise Error, "App Store Connect has no iOS version #{@version}. Create it first (upload: metadata)." if version.nil?

    state = version.dig("attributes", "appVersionState")
    raise Error, "Version #{@version} is not editable (appVersionState #{state.inspect})" unless EDITABLE_STATES.include?(state)

    version.fetch("id")
  end

  def find_localization(version_id)
    localizations = get_all("/v1/appStoreVersions/#{version_id}/appStoreVersionLocalizations")
    localization = localizations.find { |item| item.dig("attributes", "locale") == LOCALE }
    raise Error, "Version #{@version} has no #{LOCALE} localization" if localization.nil?

    localization.fetch("id")
  end

  # Returns [spec_ids, targets] from Apple's reference data: the universal specs this image fits, and the
  # [placement type, placement group] pairs to fill. Group and spec ids are never hard-coded.
  def find_targets(file_size)
    data = request("GET", "/v1/appAssetLibraryRefData").fetch("data")
    attributes = Array(data).first&.fetch("attributes", nil)
    raise Error, "App Store Connect returned no asset reference data" if attributes.nil?

    spec_ids = list(attributes, "imageSpecs").select { |spec| universal_spec?(spec, file_size) }.map { |spec| spec["specId"] }
    raise Error, "No universal #{WIDTH}x#{HEIGHT} PNG specification in the reference data" if spec_ids.empty?

    feature = list(attributes, "features").find { |item| item["featureId"] == "APP_STORE_VERSIONS" }
    raise Error, "The asset library offers nothing for App Store versions (no APP_STORE_VERSIONS feature)" if feature.nil?

    ios_groups = list(attributes, "placementProfileGroups")
      .select { |group| PLATFORMS.include?(group["platform"]) }
      .map { |group| group["placementProfileGroupId"] }

    targets = PLACEMENT_TYPES.flat_map do |type|
      placement_type = list(attributes, "placementTypes").find { |item| item["placementTypeId"] == type }
      unless Array(placement_type&.fetch("acceptsAssetCategories", nil)).include?(CATEGORY)
        raise Error, "Placement type #{type} is not available for #{CATEGORY} assets"
      end

      accepting = Array(placement_type["specMappings"])
        .reject { |mapping| (Array(mapping["specs"]) & spec_ids).empty? }
        .map { |mapping| mapping["placementGroupId"] }
      allowed = Array(feature["placementPolicies"])
        .select { |policy| policy["placementType"] == type }
        .flat_map { |policy| Array(policy["groupLimits"]) }
        .flat_map { |limit| Array(limit["groupIds"]) }
      groups = accepting & allowed & ios_groups
      raise Error, "No iOS placement group takes a universal #{type} on an App Store version" if groups.empty?

      groups.map { |group| [type, group] }
    end

    [spec_ids, targets]
  end

  def list(attributes, key)
    attributes[key] || raise(Error, "The asset reference data has no #{key}")
  end

  def universal_spec?(spec, file_size)
    size = spec["dimensions"] || {}
    spec["universalAsset"] &&
      (size["minWidth"].to_i..size["maxWidth"].to_i).cover?(WIDTH) &&
      (size["minHeight"].to_i..size["maxHeight"].to_i).cover?(HEIGHT) &&
      Array(spec["fileExtensions"]).include?(".png") &&
      (PLACEMENT_TYPES - Array(spec["compatiblePlacementTypes"])).empty? &&
      file_size <= spec.fetch("maxFileSize", file_size)
  end

  # Reuses the library image uploaded from the same bytes, so a second run uploads nothing.
  def find_or_upload_image(app_id, bytes, spec_ids)
    library_id = request("GET", "/v1/apps/#{app_id}/assetLibrary").dig("data", "id")
    raise Error, "The app has no asset library" if library_id.nil?

    name = "App Store header #{Digest::SHA256.hexdigest(bytes)[0, 12]}"
    images = get_all("/v1/appAssetLibraries/#{library_id}/images", "filter[category]" => CATEGORY, "filter[referenceName]" => name)
      .select { |image| image.dig("attributes", "referenceName") == name }

    reusable = images.find { |image| (PROCESSED_STATES + ["UPLOAD_COMPLETE"]).include?(image.dig("attributes", "state")) }
    if reusable
      @log.call("Reusing library image #{name}")
      return wait_for_processing(reusable.fetch("id"), spec_ids)
    end

    if images.any? { |image| image.dig("attributes", "state") == "REJECTED" }
      raise Error, "App Review rejected this image (#{name}). Change #{IMAGE_PATH} and run again."
    end

    # Leftovers of an earlier run that never finished.
    images.each do |image|
      next unless ["AWAITING_UPLOAD", "FAILED"].include?(image.dig("attributes", "state"))

      request("DELETE", "/v1/appAssetLibraryImages/#{image.fetch('id')}")
    end

    wait_for_processing(upload_image(library_id, name, bytes), spec_ids)
  end

  # Reserve, upload the parts, commit.
  def upload_image(library_id, name, bytes)
    @log.call("Uploading #{IMAGE_PATH} (#{bytes.bytesize} bytes) as #{name}")
    image = request("POST", "/v1/appAssetLibraryImages", body: {
      data: {
        type: "appAssetLibraryImages",
        attributes: { fileName: File.basename(IMAGE_PATH), fileSize: bytes.bytesize, category: CATEGORY, referenceName: name },
        relationships: { assetLibrary: { data: { type: "appAssetLibraries", id: library_id } } }
      }
    }).fetch("data")
    image_id = image.fetch("id")

    operations = Array(image.dig("attributes", "uploadOperations"))
    raise Error, "App Store Connect returned no upload operations" if operations.empty?

    operations.each do |operation|
      # The upload URLs are pre-signed: they get the listed headers and no API token.
      headers = Array(operation["requestHeaders"]).to_h { |header| [header["name"], header["value"]] }
      part = bytes.byteslice(operation.fetch("offset"), operation.fetch("length"))
      status, = @transport.call(operation.fetch("method"), operation.fetch("url"), headers, part)
      raise Error, "Uploading a part of the image failed with HTTP #{status}" unless (200..299).cover?(status)
    end

    request("PATCH", "/v1/appAssetLibraryImages/#{image_id}", body: {
      data: { type: "appAssetLibraryImages", id: image_id, attributes: { uploaded: true } }
    })
    image_id
  end

  def wait_for_processing(image_id, spec_ids)
    deadline = Time.now + PROCESSING_TIMEOUT
    loop do
      attributes = request("GET", "/v1/appAssetLibraryImages/#{image_id}").dig("data", "attributes") || {}
      state = attributes["state"]
      if PROCESSED_STATES.include?(state)
        unless spec_ids.include?(attributes["specId"])
          raise Error, "App Store Connect matched the image to specification #{attributes['specId'].inspect}, not a universal header one"
        end

        return image_id
      end
      raise Error, "Processing the image failed: #{JSON.generate(attributes['stateDetails'])}" if state == "FAILED"
      raise Error, "The image is still #{state.inspect} after #{PROCESSING_TIMEOUT} seconds. Run again later." if Time.now > deadline

      @log.call("Waiting for App Store Connect to process the image (#{state})")
      sleep(POLL_INTERVAL)
    end
  end

  # Makes the header and search results placements of the localization show exactly this image.
  # Placements cannot be edited, so wrong ones are deleted (their images stay in the library).
  def place(localization_id, image_id, targets)
    current = current_placements(localization_id)
    # One placement per target is enough.
    keep = current
      .select { |placement| targets.include?(target_of(placement)) && shows?(placement, image_id) }
      .uniq { |placement| target_of(placement) }

    (current - keep).each do |placement|
      @log.call("Removing the old #{target_of(placement).join(' / ')} placement")
      request("DELETE", "/v1/appAssetLibraryPlacements/#{placement.fetch('id')}")
    end

    missing = targets - keep.map { |placement| target_of(placement) }
    missing.each do |type, group|
      @log.call("Placing the image: #{type} / #{group}")
      request("POST", "/v1/appAssetLibraryPlacements", body: {
        data: {
          type: "appAssetLibraryPlacements",
          attributes: { placementType: type, placementGroup: group },
          relationships: {
            image: { data: { type: "appAssetLibraryImages", id: image_id } },
            appStoreVersionLocalization: { data: { type: "appStoreVersionLocalizations", id: localization_id } }
          }
        }
      })
    end

    placed = current_placements(localization_id).select { |placement| shows?(placement, image_id) }.map { |placement| target_of(placement) }
    lost = targets - placed
    raise Error, "App Store Connect does not list these placements after the upload: #{lost.inspect}" unless lost.empty?

    @log.call("Version #{@version} (#{LOCALE}) shows the header image in: #{targets.map { |target| target.join(' / ') }.join(', ')}")
    @log.call("Nothing was submitted for review.")
  end

  def current_placements(localization_id)
    get_all(
      "/v1/appStoreVersionLocalizations/#{localization_id}/placements",
      "filter[placementType]" => PLACEMENT_TYPES.join(","),
      "include" => "image"
    )
  end

  def target_of(placement)
    [placement.dig("attributes", "placementType"), placement.dig("attributes", "placementGroup")]
  end

  def shows?(placement, image_id)
    placement.dig("relationships", "image", "data", "id") == image_id && placement.dig("attributes", "state") != "FAILED"
  end

  # Every item of a collection, following the pagination links.
  def get_all(path, query = {})
    response = request("GET", path, query: query)
    items = response.fetch("data")
    while (next_url = response.dig("links", "next"))
      response = request("GET", next_url)
      items += response.fetch("data")
    end
    items
  end

  def request(method, path, query: {}, body: nil)
    url = path.start_with?("https://") ? path : "#{API}#{path}"
    url += "?#{URI.encode_www_form(query)}" unless query.empty?
    raise Error, "Refusing to send the API token to #{url}" unless url.start_with?("#{API}/")

    @token.refresh! if @token.expiration - Time.now < 60
    headers = { "Authorization" => "Bearer #{@token.text}" }
    headers["Content-Type"] = "application/json" if body
    status, response = @transport.call(method, url, headers, body && JSON.generate(body))

    return response.to_s.empty? ? {} : JSON.parse(response) if (200..299).cover?(status)

    raise Error, failure_message(method, url, status, response)
  end

  def failure_message(method, url, status, response)
    details = begin
      JSON.parse(response.to_s).fetch("errors").map { |error| [error["code"], error["detail"] || error["title"]].compact.join(": ") }
    rescue JSON::ParserError, KeyError
      [response.to_s[0, 300]]
    end
    hint = case status
           when 403 then " The API key needs the Account Holder, Admin or App Manager role for the asset library."
           when 404 then " The endpoint or the resource is not available."
           end
    "#{method} #{URI(url).path} failed with HTTP #{status}: #{details.join('; ')}#{hint}"
  end

  def send_request(method, url, headers, body)
    uri = URI(url)
    request = Net::HTTPGenericRequest.new(method, !body.nil?, true, uri, headers)
    request.body = body
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 300) { |http| http.request(request) }
    [response.code.to_i, response.body]
  end
end
