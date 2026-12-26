# Run with `trmnlp test`. photos.json is what a Micropub endpoint answers to q=source.
RSpec.describe "IndieWeb Photos" do
  let(:list) { JSON.parse(File.read(File.join(__dir__, "photos.json"))) }
  let(:post) { list["items"].first["properties"] }
  let(:custom_fields) { { micropub_url: "https://blog.example/micropub", api_token: "secret" } }
  let(:mocks) do
    Dir[File.join(__dir__, "photos/*")].to_h { |file| [ url(File.basename(file)), { body: File.binread(file) } ] }
      .merge("https://blog.example/micropub?*" => { json: list })
  end

  def url(name) = "https://blog.example/img/#{name}"
  def pick(**) = trmnl.transform(mocks:, custom_fields:, **)
  def render(**) = trmnl.render(mocks:, custom_fields:, **)

  # [left, top, right, bottom] of each photo on the screen.
  def shown(screen)
    screen.evaluate("[...document.querySelectorAll('.photo')].filter(el => el.checkVisibility()).map(el => { const b = el.getBoundingClientRect(); return [b.left, b.top, b.right, b.bottom] })")
  end

  it_behaves_like "a publishable recipe"

  %w[og_png v2].each do |device|
    it "puts two portrait photos side by side on #{device}, and one on it upright" do
      left, right = shown(screen = render(device:)).sort
      expect(right[0]).to be > left[2]
      expect(right[1]).to eq(left[1])
      expect(screen).to have_no_overflow
      expect(shown(screen = render(device:, orientation: :portrait)).size).to eq(1)
      expect(screen).to have_no_overflow
    end

    it "shows one landscape photo on #{device}, and two on top of each other on it upright" do
      post["photo"] = [ url("landscape-1.webp"), url("landscape-2.webp") ]
      expect(shown(screen = render(device:)).size).to eq(1)
      expect(screen).to have_no_overflow
      top, bottom = shown(screen = render(device:, orientation: :portrait)).sort_by { _1[1] }
      expect(bottom[1]).to be > top[3]
      expect(screen).to have_no_overflow
    end
  end

  it "reads the token from the settings and never sends it to the image server" do
    list_request, *images = pick.requests
    expect(list_request.to_s).to include("Bearer secret")
    expect(images).not_to be_empty
    expect(images.map(&:to_s)).to all(satisfy { !_1.include?("secret") })
  end

  %w[portrait-1.webp portrait-lossless.webp portrait-alpha.webp portrait.png portrait.jpg portrait-sideways.jpg].each do |name|
    it "sees that #{name} is a portrait photo" do
      post["photo"] = [ url(name) ]
      expect(pick.data["shape"]).to eq("portrait")
    end
  end

  it "never pairs photos of different shapes or from different posts" do
    post["photo"] = [ url("portrait-1.webp"), url("landscape-1.webp") ]
    list["items"] << { "type" => [ "h-entry" ], "properties" => { "photo" => [ url("portrait-2.webp"), url("landscape-2.webp") ] } }
    5.times { expect(pick.data["photos"].size).to eq(1) }
  end

  it "doesn't show the same photo twice in a row" do
    previous_merge_variables = { "photos" => [ { "url" => url("portrait-1.webp") } ] }
    5.times { expect(pick(previous_merge_variables:).data["photos"].first["url"]).to eq(url("portrait-2.webp")) }
  end

  it "leaves out drafts and scheduled posts when the server sends them anyway" do
    draft = { "properties" => { "post-status" => [ "draft" ], "photo" => [ url("landscape-1.webp") ] } }
    scheduled = { "properties" => { "published" => [ "2999-01-01T00:00:00Z" ], "photo" => [ url("landscape-1.webp") ] } }
    list["items"] = [ draft, scheduled ]
    expect(pick.data["photos"]).to eq([])
    expect(render).to have_text("No photos yet")
  end

  {
    "Berlin, Germany" => { "properties" => { "locality" => [ "Berlin" ], "country-name" => [ "Germany" ] } },
    "Singapore" => { "properties" => { "locality" => [ "Singapore" ], "country-name" => [ "Singapore" ] } },
    "Café Central" => { "type" => [ "h-card" ], "properties" => { "name" => [ "Café Central" ] } },
    "Vienna" => "Vienna",
    nil => "geo:48.2,16.37"
  }.each do |name, location|
    it "reads #{location} as #{name.inspect}" do
      post["location"] = [ location ]
      expect(pick.data["location"]).to eq(name)
    end
  end

  it "reads WordPress's answer: plain photo URLs, a location without a list, posts without photos" do
    post["photo"] = [ url("portrait-1.webp") ]
    post["location"] = post["location"].first
    list["items"] << { "properties" => { "published" => [ "2022-05-01T12:00:00+02:00" ], "name" => [ "Text only" ], "content" => [ "Hi" ] } }
    expect(pick.data).to include("location" => "Berlin, Germany", "photos" => [ { "url" => url("portrait-1.webp"), "alt" => "", "camera" => nil } ])
  end

  it "shows the place and the day the blog wrote, whatever the time zone" do
    post["published"] = [ "2026-04-24T23:30:00-05:00" ]
    expect(render).to have_css(".title_bar .title", exact_text: "Berlin, Germany · 24 Apr 2026", normalize_ws: true)
    post.delete("location")
    expect(render).to have_css(".title_bar .title", exact_text: "24 Apr 2026", normalize_ws: true)
  end

  it "keeps the place and the camera in a narrow view on an upright screen, not the date" do
    # have_no_text also finds hidden text.
    date_shown = "document.querySelector('.title_bar .title span').checkVisibility()"
    %w[half_vertical quadrant].each do |view|
      expect(render(view:).evaluate(date_shown)).to be(true)
      expect(render(view:, orientation: :portrait).evaluate(date_shown)).to be(false)
    end
  end

  it "shows the camera alone without a place and a date, and no footer without any" do
    post.delete("location")
    post.delete("published")
    expect(render).to have_css(".title_bar", exact_text: "FUJIFILM X100VI", normalize_ws: true)
    post["photo"] = [ url("portrait-1.webp") ]
    expect(render).to have_no_css(".title_bar")
  end

  it "shows the photo alone when its size can't be read" do
    mocks.merge!(url("portrait-1.webp") => { status: 500 }, url("portrait-2.webp") => { status: 500 })
    expect(pick.data["photos"].size).to eq(1)
  end

  it "says so when the token is refused" do
    mocks["https://blog.example/micropub?*"] = { status: 401, json: { error: "unauthorized" } }
    expect(render).to have_text("Your blog didn't answer")
  end
end
