"""
Applet: API text
Summary: API text display
Description: Display text from an API endpoint.
Author: Michael Yagi
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("images/plex_banner.jpg", PLEX_BANNER_ASSET = "file")
load("images/plex_banner_portrait.jpg", PLEX_BANNER_PORTRAIT_ASSET = "file")
load("images/plex_icon.jpg", PLEX_ICON_ASSET = "file")
load("random.star", "random")
load("render.star", "render")
load("schema.star", "schema")
load("time.star", "time")  # Used by the start time option

PLEX_BANNER = PLEX_BANNER_ASSET.readall()
PLEX_BANNER_PORTRAIT = PLEX_BANNER_PORTRAIT_ASSET.readall()
PLEX_ICON = PLEX_ICON_ASSET.readall()

MAX_TEXT_LENGTH = 1000
GET_TOP = 15

# Only ask Plex for the most recent items; large servers can return a response too big to read
FETCH_LIMIT = 100
LIMIT_PARAMS = "X-Plex-Container-Start=0&X-Plex-Container-Size=" + str(FETCH_LIMIT)

# How long to cache Tautulli's user list, so a new alias shows up within this time
TAUTULLI_TTL_SECONDS = 300

def main(config):
    plex_server_url = config.str("plex_server_url", "")
    plex_token = config.str("plex_token", "")
    show_heading = config.bool("show_heading", True)
    show_start_time = config.bool("show_start_time", False)
    timezone = config.get("$tz", time.tz())
    show_only_artwork = config.bool("show_only_artwork", False)
    heading_color = config.str("heading_color", "#FFA500")
    font_color = config.str("font_color", "#FFFFFF")
    show_summary = config.bool("show_summary", False)
    vertical_scroll = config.bool("vertical_scroll", False)
    show_recent = config.bool("show_recent", True)
    show_added = config.bool("show_added", True)
    show_library = config.bool("show_library", True)
    filter_movie = config.bool("filter_movie", True)
    filter_tv = config.bool("filter_tv", True)
    filter_music = config.bool("filter_music", True)
    show_playing = config.bool("show_playing", False)
    show_username = config.bool("show_username", False)
    username_color = config.str("username_color", "#00BFFF")
    hide_not_available = config.bool("hide_not_available", False)
    tautulli_url = config.str("tautulli_url", "")
    tautulli_api_key = config.str("tautulli_api_key", "")
    use_tautulli_alias = config.bool("use_tautulli_alias", False)
    hide_when_idle = config.bool("hide_when_idle", False)
    fit_screen = config.bool("fit_screen", True)
    debug_output = config.bool("debug_output", False)

    if show_only_artwork:
        show_heading = False
        show_summary = False
        vertical_scroll = False

    ttl_seconds = 5

    plex_endpoints = []

    # With "Hide when nothing is playing", leave Playing out of the rotation while nothing is playing
    playing_idle = False
    if show_playing and hide_when_idle and plex_server_url != "" and plex_token != "":
        playing_idle = nothing_playing(plex_server_url, plex_token, filter_movie, filter_tv, filter_music, debug_output, ttl_seconds)

    if show_playing == True and not playing_idle:
        plex_endpoints.append({"title": "Playing", "endpoint": "/status/sessions", "id": 1})

    if show_added == True:
        plex_endpoints.append({"title": "Added", "endpoint": "/library/recentlyAdded?" + LIMIT_PARAMS, "id": 2})

    if show_recent == True:
        plex_endpoints.append({"title": "Played", "endpoint": "/status/sessions/history/all?sort=viewedAt:desc&" + LIMIT_PARAMS, "id": 3})

    if show_library == True:
        plex_endpoints.append({"title": "Library", "endpoint": "/library/sections", "id": 4})

    # Playing was the only view and nothing is playing: render nothing so the app is skipped
    if playing_idle and len(plex_endpoints) == 0:
        if debug_output:
            print("Nothing playing, skipping render")
        return []

    endpoint_map = {"title": "None", "endpoint": "", "id": 0}
    if len(plex_endpoints) > 0:
        random_endpoint_index = random.number(0, len(plex_endpoints) - 1)
        endpoint_map = plex_endpoints[random_endpoint_index]

    if debug_output:
        print("------------------------------")
        print("CONFIG - plex_server_url: " + plex_server_url)
        print("CONFIG - plex_token: " + plex_token)
        print("CONFIG - ttl_seconds: " + str(ttl_seconds))
        print("CONFIG - debug_output: " + str(debug_output))
        print("CONFIG - endpoint_map: " + str(endpoint_map))
        print("CONFIG - show_summary: " + str(show_summary))
        print("CONFIG - vertical_scroll: " + str(vertical_scroll))
        print("CONFIG - show_recent: " + str(show_recent))
        print("CONFIG - show_added: " + str(show_added))
        print("CONFIG - show_playing: " + str(show_playing))
        print("CONFIG - show_username: " + str(show_username))
        print("CONFIG - hide_not_available: " + str(hide_not_available))
        print("CONFIG - filter_movie: " + str(filter_movie))
        print("CONFIG - filter_tv: " + str(filter_tv))
        print("CONFIG - filter_music: " + str(filter_music))
        print("CONFIG - show_heading: " + str(show_heading))
        print("CONFIG - show_start_time: " + str(show_start_time))
        print("CONFIG - timezone: " + timezone)
        print("CONFIG - show_only_artwork: " + str(show_only_artwork))
        print("CONFIG - heading_color: " + heading_color)
        print("CONFIG - font_color: " + font_color)
        print("CONFIG - username_color: " + username_color)
        print("CONFIG - tautulli_url: " + tautulli_url)
        print("CONFIG - use_tautulli_alias: " + str(use_tautulli_alias))
        print("CONFIG - hide_when_idle: " + str(hide_when_idle))
        print("CONFIG - fit_screen: " + str(fit_screen))

    tautulli = None
    if use_tautulli_alias and tautulli_url != "" and tautulli_api_key != "":
        tautulli = {"url": tautulli_url, "api_key": tautulli_api_key}

    return get_text(plex_server_url, plex_token, endpoint_map, debug_output, fit_screen, filter_movie, filter_tv, filter_music, show_heading, show_only_artwork, show_summary, vertical_scroll, show_username, username_color, show_start_time, timezone, hide_not_available, heading_color, font_color, ttl_seconds, tautulli)

def get_text(plex_server_url, plex_token, endpoint_map, debug_output, fit_screen, filter_movie, filter_tv, filter_music, show_heading, show_only_artwork, show_summary, vertical_scroll, show_username, username_color, show_start_time, timezone, hide_not_available, heading_color, font_color, ttl_seconds, tautulli = None):
    # Beyond this point show_summary selects the vertical scroll layout;
    # include_summary decides whether the summary text is shown in it
    include_summary = show_summary
    if vertical_scroll:
        show_summary = True

    base_url = plex_server_url
    if base_url.endswith("/"):
        base_url = base_url[0:len(base_url) - 1]

    display_message_string = ""
    if plex_server_url == "" or plex_token == "":
        display_message_string = "Plex API URL and Plex API key must not be blank"
    elif endpoint_map["id"] == 0:
        display_message_string = "Select recent, added, library or playing"
    elif filter_movie == False and filter_music == False and filter_tv == False:
        display_message_string = "Select at least 1 filter"
    else:
        headerMap = {
            "Accept": "application/json",
            "X-Plex-Token": plex_token,
        }

        api_endpoint = plex_server_url
        if plex_server_url.endswith("/"):
            api_endpoint = plex_server_url[0:len(plex_server_url) - 1] + endpoint_map["endpoint"]
        else:
            api_endpoint = plex_server_url + endpoint_map["endpoint"]

        # Get Plex API content
        content = get_data(api_endpoint, debug_output, headerMap, ttl_seconds)

        if content != None and len(content) > 0:
            output = json.decode(content, None)

            if output != None:
                output_keys = output.keys()
                valid_parent_map = False
                for key in output_keys:
                    if key == "MediaContainer":
                        valid_parent_map = True
                        break

                if valid_parent_map == True:
                    using_portrait_banner = False

                    marquee_text_array = [
                        {"type": "heading", "message": endpoint_map["title"], "color": heading_color},
                        {"type": "title", "message": "Not Available", "color": font_color},
                        {"type": "body", "message": "Not Available", "color": font_color},
                    ]

                    if show_summary:
                        img = PLEX_BANNER_PORTRAIT
                    else:
                        img = PLEX_BANNER

                    # Get media list and filter
                    found_media = False
                    if output["MediaContainer"]["size"] > 0:
                        # Check if has needed keys
                        valid_media_container_key = False
                        media_container_keys = output["MediaContainer"].keys()
                        for media_container_key in media_container_keys:
                            if endpoint_map["id"] == 4 and media_container_key == "Directory":
                                valid_media_container_key = True
                                break
                            elif (endpoint_map["id"] == 1 or endpoint_map["id"] == 2 or endpoint_map["id"] == 3) and media_container_key == "Metadata":
                                valid_media_container_key = True
                                break

                        if valid_media_container_key:
                            metadata_list = []
                            library_type = ""
                            if endpoint_map["id"] == 4:
                                if filter_movie or filter_music or filter_tv:
                                    # Get random library
                                    library_list = output["MediaContainer"]["Directory"]
                                    allowable_media = []
                                    if filter_movie:
                                        allowable_media.append("movie")
                                    if filter_tv:
                                        allowable_media.append("show")
                                    if filter_music:
                                        allowable_media.append("artist")

                                    library_key = 0
                                    if len(allowable_media) > 0:
                                        allowed_media = allowable_media[random.number(0, len(allowable_media) - 1)]
                                        for library in library_list:
                                            if library["type"] == allowed_media:
                                                library_type = library["type"]
                                                library_key = library["key"]
                                                break

                                        #  1 = movie 2 = show 3 = season 4 = episode
                                        media_type = ""
                                        library_type_enum = 0
                                        if library_type == "movie":
                                            media_type = "Movie"
                                        elif library_type == "show":
                                            # Try to find episodes
                                            library_type_enum = 4
                                            media_type = "TV Show"
                                        elif library_type == "artist":
                                            media_type = "Music"

                                        library_url = base_url + "/library/sections/" + library_key + "/all"
                                        if library_type_enum > 0:
                                            library_url = base_url + "/library/sections/" + library_key + "/all?type=" + str(library_type_enum)

                                        library_content = get_data(library_url, debug_output, headerMap, ttl_seconds)
                                        library_output = json.decode(library_content, None)
                                        if library_output != None and library_output["MediaContainer"]["size"] > 0:
                                            metadata_list = library_output["MediaContainer"]["Metadata"]
                                        else:
                                            display_message_string = "No results for " + endpoint_map["title"] + " " + media_type
                                            return display_message(debug_output, [{"message": display_message_string, "color": font_color}])
                                    else:
                                        display_message_string = "No results for " + endpoint_map["title"]
                                        return display_message(debug_output, [{"message": display_message_string, "color": "#FF0000"}])
                                else:
                                    display_message_string = "All filters enabled"
                                    return display_message(debug_output, [{"message": display_message_string, "color": "#FF0000"}])
                            elif filter_movie and filter_music and filter_tv:
                                metadata_list = output["MediaContainer"]["Metadata"]
                                if endpoint_map["id"] != 4 and len(metadata_list) > GET_TOP:
                                    metadata_list = metadata_list[0:GET_TOP]
                            else:
                                m_list = output["MediaContainer"]["Metadata"]
                                for metadata in m_list:
                                    if matches_filters(metadata, filter_movie, filter_tv, filter_music):
                                        metadata_list.append(metadata)
                                    if endpoint_map["id"] != 4 and len(metadata_list) > GET_TOP:
                                        break

                            # Process text
                            if len(metadata_list) > 0:
                                found_media = True
                                random_index = random.number(0, len(metadata_list) - 1)
                                if library_type == "artist":
                                    # Try to find albums
                                    library_content = get_data(base_url + metadata_list[random_index]["key"], debug_output, headerMap, ttl_seconds)
                                    library_output = json.decode(library_content, None)
                                    if library_output != None and library_output["MediaContainer"]["size"] > 0:
                                        metadata_list = library_output["MediaContainer"]["Metadata"]
                                        random_index = random.number(0, len(metadata_list) - 1)

                                metadata_keys = metadata_list[random_index].keys()

                                if debug_output:
                                    print("List size: " + str(len(metadata_list)))
                                    print("Random index: " + str(random_index))

                                is_clip = False
                                for key in metadata_keys:
                                    if key == "subtype" and metadata_list[random_index]["subtype"] == "clip":
                                        is_clip = True
                                        break

                                # Relabel
                                media_type = "Movie"
                                if is_clip:
                                    media_type = "Clip"
                                elif metadata_list[random_index]["type"] == "season" or metadata_list[random_index]["type"] == "episode" or metadata_list[random_index]["type"] == "show":
                                    media_type = "TV Show"
                                elif metadata_list[random_index]["type"] == "album" or metadata_list[random_index]["type"] == "track" or metadata_list[random_index]["type"] == "artist":
                                    media_type = "Music"
                                elif metadata_list[random_index]["type"] == "movie":
                                    media_type = "Movie"

                                # Find title
                                header_text = ""
                                if show_heading:
                                    header_text = media_type + " " + endpoint_map["title"]

                                header_text = header_text.strip()

                                # Add when playback started
                                if show_start_time and (endpoint_map["id"] == 1 or endpoint_map["id"] == 3):
                                    start_time_text = get_start_time_text(metadata_list[random_index], endpoint_map["id"], timezone)
                                    if len(start_time_text) > 0:
                                        header_text = (header_text + " " + start_time_text).strip()
                                    if debug_output:
                                        print("start_time_text: " + start_time_text)

                                if debug_output:
                                    print("header_text: " + header_text)

                                title = ""
                                parent_title = ""
                                grandparent_title = ""
                                for key in metadata_keys:
                                    if key == "title":
                                        title = metadata_list[random_index][key]
                                    elif key == "parentTitle":
                                        parent_title = metadata_list[random_index][key]
                                    elif key == "grandparentTitle":
                                        grandparent_title = metadata_list[random_index][key]

                                if len(grandparent_title) > 0:
                                    grandparent_title = grandparent_title + " - "
                                if len(parent_title) > 0:
                                    parent_title = parent_title + ": "

                                # Find summary
                                title_text = ""
                                if show_summary:
                                    title_text = grandparent_title + parent_title + title
                                    title_text = title_text.strip()
                                    contains_summary = False
                                    has_key = False
                                    for m_key in metadata_list[random_index].keys():
                                        if m_key == "summary" and len(metadata_list[random_index][m_key].strip()) > 0:
                                            contains_summary = True

                                        if m_key == "key":
                                            has_key = True

                                    # Check if summary exists
                                    if include_summary and contains_summary == False and has_key:
                                        child_metadata = get_data(base_url + metadata_list[random_index]["key"], debug_output, headerMap, ttl_seconds)
                                        child_metadata_output = json.decode(child_metadata, None)

                                        if child_metadata_output != None:
                                            valid = False
                                            for m_key in child_metadata_output.keys():
                                                if m_key == "MediaContainer":
                                                    valid = True
                                                    break
                                            if valid and child_metadata_output["MediaContainer"]["size"] > 0:
                                                child_metadata_first = child_metadata_output["MediaContainer"]["Metadata"][0]
                                                for m_key in child_metadata_first.keys():
                                                    if m_key == "summary" and len(child_metadata_first[m_key].strip()) > 0:
                                                        metadata_list[random_index][m_key] = child_metadata_first[m_key].strip()
                                                        contains_summary = True
                                                        break

                                    body_text = ""
                                    if include_summary and contains_summary:
                                        body_text = metadata_list[random_index]["summary"]
                                    elif vertical_scroll:
                                        # Keep the vertical layout and show only the heading and title
                                        body_text = ""
                                    else:
                                        body_text = grandparent_title + parent_title + title
                                        body_text = body_text.strip()
                                        show_summary = False
                                        if debug_output:
                                            print("body_text: " + body_text)
                                    if debug_output:
                                        print("title_text: " + title_text)

                                        output_str = body_text[0:len(body_text)]
                                        if len(output_str) > 200:
                                            output_str = output_str[0:200] + "..."

                                        print("body_text: " + output_str)
                                else:
                                    body_text = grandparent_title + parent_title + title
                                    body_text = body_text.strip()
                                    if debug_output:
                                        print("body_text: " + body_text)

                                if len(title_text) >= MAX_TEXT_LENGTH:
                                    title_text = title_text[0:MAX_TEXT_LENGTH] + "..."
                                    print("Title text truncated")

                                if len(body_text) >= MAX_TEXT_LENGTH:
                                    body_text = body_text[0:MAX_TEXT_LENGTH] + "..."
                                    print("Body text truncated")

                                # Find the Plex user playing (or who played) the media
                                username_text = ""
                                if show_username and (endpoint_map["id"] == 1 or endpoint_map["id"] == 3):
                                    username = get_username(metadata_list[random_index], base_url, debug_output, headerMap, tautulli)
                                    if len(username) > 0:
                                        username_text = "by " + username
                                    if debug_output:
                                        print("username: " + username)

                                # Find art
                                image_map = find_valid_image(metadata_list[random_index], base_url, debug_output, headerMap, show_summary, ttl_seconds)
                                img = image_map["img"]
                                art_type = image_map["art_type"]
                                img_url = image_map["img_url"]
                                validated_image = image_map["validated_image"]

                                # If art/thumb not found, try to look for specific metadata art/thumb
                                if (show_summary and (art_type == "art" or art_type == "parentArt" or art_type == "grandparentArt")) or (show_summary == False and (art_type == "thumb" or art_type == "parentThumb" or art_type == "grandparentThumb")):
                                    if debug_output:
                                        if show_summary:
                                            print("Only art found, looking further for thumbnails")
                                        else:
                                            print("Only thumbnails found, looking further for art")
                                    single_metadata = base_url + metadata_list[random_index]["key"]
                                    single_metadata_json = get_data(single_metadata, debug_output, headerMap, ttl_seconds)
                                    metadata_output = json.decode(single_metadata_json, None)

                                    if metadata_output != None:
                                        valid = False
                                        for m_key in metadata_output.keys():
                                            if m_key == "MediaContainer":
                                                valid = True
                                        if valid and metadata_output["MediaContainer"]["size"] > 0:
                                            sub_image_map = find_valid_image(metadata_output["MediaContainer"]["Metadata"][0], base_url, debug_output, headerMap, show_summary, ttl_seconds)
                                            sub_img = sub_image_map["img"]
                                            sub_art_type = sub_image_map["art_type"]
                                            sub_img_url = sub_image_map["img_url"]
                                            sub_validated_image = sub_image_map["validated_image"]

                                            if (show_summary == False and (sub_art_type == "art" or sub_art_type == "parentArt" or sub_art_type == "grandparentArt")) or (show_summary and (sub_art_type == "thumb" or sub_art_type == "parentThumb" or sub_art_type == "grandparentThumb")):
                                                if debug_output:
                                                    print("Identified art in metadata")
                                                img = sub_img
                                                art_type = sub_art_type
                                                img_url = sub_img_url
                                                validated_image = sub_validated_image

                                if img == None:
                                    if len(validated_image) > 0:
                                        img = validated_image
                                        if debug_output:
                                            print("Using image type " + art_type + ": " + img_url)
                                    else:
                                        if debug_output:
                                            print("Media image not detected, using Plex banner")
                                        if show_summary:
                                            using_portrait_banner = True
                                            img = PLEX_BANNER_PORTRAIT
                                        else:
                                            img = PLEX_BANNER
                                elif debug_output:
                                    print("Using image type " + art_type + ": " + img_url)

                                if show_summary:
                                    marquee_text_array = [
                                        {"type": "heading", "message": header_text, "color": "#FFFFFF"},
                                        {"type": "user", "message": username_text, "color": username_color},
                                        {"type": "title", "message": title_text, "color": heading_color},
                                        {"type": "body", "message": body_text, "color": font_color},
                                    ]
                                else:
                                    marquee_text_array = [
                                        {"type": "heading", "message": header_text, "color": heading_color},
                                        {"type": "user", "message": username_text, "color": username_color},
                                        {"type": "body", "message": body_text, "color": font_color},
                                    ]

                                if debug_output and show_summary == False:
                                    print("Full title: " + header_text + " " + body_text)
                        else:
                            display_message_string = "No results for " + endpoint_map["title"]
                            return display_message(debug_output, [{"message": display_message_string, "color": "#FF0000"}])

                    # Nothing matched (e.g. nothing playing): show only the Plex logo instead of "Not Available"
                    if hide_not_available and found_media == False:
                        return display_message(debug_output, [{"message": "Nothing to show for " + endpoint_map["title"], "color": font_color}])

                    # img = PLEX_BANNER_PORTRAIT
                    # using_portrait_banner = True

                    if show_summary and show_only_artwork == False:
                        rendered_image = render.Image(
                            width = 22,
                            src = img,
                        )
                    elif fit_screen and show_only_artwork == False:
                        rendered_image = render.Image(
                            width = 64,
                            src = img,
                        )
                    elif fit_screen and show_only_artwork == True:
                        rendered_image = render.Image(
                            height = 32,
                            src = img,
                        )
                    elif fit_screen == False and show_only_artwork == True:
                        rendered_image = render.Image(
                            width = 64,
                            src = img,
                        )
                    else:
                        rendered_image = render.Image(
                            height = (32 - 7),
                            src = img,
                        )

                    return render_marquee(show_only_artwork, marquee_text_array, rendered_image, show_summary, debug_output, using_portrait_banner)

                else:
                    display_message_string = "No valid results for " + endpoint_map["title"]
            else:
                display_message_string = "Possible malformed JSON for " + endpoint_map["title"]
        else:
            display_message_string = "Check API URL & key for " + endpoint_map["title"]

    return display_message(debug_output, [{"message": display_message_string, "color": "#FF0000"}])

def matches_filters(metadata, filter_movie, filter_tv, filter_music):
    media_type = metadata.get("type", "")
    is_clip = metadata.get("subtype", "") == "clip"
    if filter_movie and media_type == "movie" and not is_clip:
        return True
    if filter_tv and (is_clip or media_type == "season" or media_type == "episode" or media_type == "show"):
        return True
    if filter_music and (media_type == "album" or media_type == "track" or media_type == "artist"):
        return True
    return False

def nothing_playing(plex_server_url, plex_token, filter_movie, filter_tv, filter_music, debug_output, ttl_seconds):
    base_url = plex_server_url
    if base_url.endswith("/"):
        base_url = base_url[0:len(base_url) - 1]

    headerMap = {"Accept": "application/json", "X-Plex-Token": plex_token}
    content = get_data(base_url + "/status/sessions", debug_output, headerMap, ttl_seconds)
    if content == None:
        # Let the normal path report the error rather than hiding the app
        return False

    output = json.decode(content, None)
    if type(output) != "dict" or type(output.get("MediaContainer")) != "dict":
        return False

    sessions = output["MediaContainer"].get("Metadata", [])
    if type(sessions) != "list":
        sessions = []

    # Only sessions the Playing view would show count, so a filtered-out stream doesn't keep the app in the rotation
    for metadata in sessions:
        if type(metadata) == "dict" and matches_filters(metadata, filter_movie, filter_tv, filter_music):
            return False

    if debug_output:
        print("Nothing playing that matches the filters (" + str(len(sessions)) + " session(s) in total)")
    return True

def get_start_time_text(metadata, endpoint_id, timezone):
    start = None
    if endpoint_id == 3:
        # History items record when the item was viewed
        viewed_at = metadata.get("viewedAt")
        if type(viewed_at) == "int" or type(viewed_at) == "float":
            start = time.from_timestamp(int(viewed_at))
    elif endpoint_id == 1:
        # Sessions only report how far into the item playback is, so work back from now
        view_offset = metadata.get("viewOffset")
        if type(view_offset) == "int" or type(view_offset) == "float":
            start = time.now() - time.parse_duration(str(int(view_offset)) + "ms")

    if start == None:
        return ""

    start = start.in_location(timezone)
    now = time.now().in_location(timezone)
    if start.format("2006-01-02") == now.format("2006-01-02"):
        return start.format("3:04PM")
    return start.format("1/2 3:04PM")

def get_username(metadata, base_url, debug_output, headerMap, tautulli = None):
    plex_user = get_plex_user(metadata, base_url, debug_output, headerMap)
    if tautulli != None and (plex_user["id"] != "" or plex_user["name"] != ""):
        result = get_tautulli_alias(tautulli, plex_user["id"], plex_user["name"], debug_output)
        if len(result["alias"]) > 0:
            return result["alias"]
        if debug_output:
            print("Tautulli alias not used: " + result["error"])

            # Show why on the display too, since app logs can be hard to reach
            return (plex_user["name"] + " (Tautulli: " + result["error"] + ")").strip()
    return plex_user["name"]

def get_tautulli_alias(tautulli, plex_id, plex_name, debug_output):
    # Tautulli's friendly_name is the alias set in Tautulli; it equals the username when no alias is set
    url = tautulli["url"].strip()
    if url.endswith("/"):
        url = url[0:len(url) - 1]
    if not url.endswith("/api/v2"):
        url = url + "/api/v2"

    res = http.get(url, params = {"apikey": tautulli["api_key"], "cmd": "get_users"}, ttl_seconds = TAUTULLI_TTL_SECONDS)
    if debug_output:
        print("Tautulli get_users status: " + str(res.status_code))
    if res.status_code != 200:
        return {"alias": "", "error": "HTTP " + str(res.status_code)}

    output = json.decode(res.body(), None)
    if type(output) != "dict" or type(output.get("response")) != "dict":
        return {"alias": "", "error": "not a Tautulli API response, check the URL"}
    response = output["response"]
    if response.get("result") != "success":
        message = response.get("message")
        return {"alias": "", "error": str(message) if message != None else "request failed"}
    users = response.get("data", [])
    if type(users) != "list":
        return {"alias": "", "error": "unexpected user list"}

    # Match the way Tautulli does: by Plex account ID, except for the server owner,
    # who is account 1 on the Plex server but has their plex.tv ID in Tautulli.
    if plex_id != "" and plex_id != "1":
        for user in users:
            if type(user) == "dict" and str(user.get("user_id", "")) == plex_id:
                return {"alias": tautulli_friendly_name(user), "error": "no friendly name"}

    if plex_name != "":
        lower_name = plex_name.lower()
        for user in users:
            if type(user) != "dict":
                continue
            for key in ["username", "email"]:
                value = user.get(key)
                if type(value) == "string" and value.lower() == lower_name:
                    return {"alias": tautulli_friendly_name(user), "error": "no friendly name"}

    # The owner's title on the Plex server can differ from their username; Tautulli marks them as admin
    if plex_id == "1":
        for user in users:
            if type(user) == "dict" and str(user.get("is_admin", "")) == "1":
                return {"alias": tautulli_friendly_name(user), "error": "no friendly name"}

    return {"alias": "", "error": ("no user " + plex_name + " id " + plex_id).replace("  ", " ")}

def tautulli_friendly_name(user):
    name = user.get("friendly_name")
    if type(name) == "string" and len(name.strip()) > 0:
        return name.strip()
    return ""

def get_plex_user(metadata, base_url, debug_output, headerMap):
    # Now playing sessions include the user directly
    user = metadata.get("User")
    if type(user) == "dict":
        title = user.get("title", "")
        user_id = user.get("id")
        user_id = "" if user_id == None else str(user_id)
        if type(title) == "string" and len(title.strip()) > 0:
            return {"name": title.strip(), "id": user_id}

    # History items only include an account ID, so look it up in the server's accounts
    account_id = metadata.get("accountID")
    if account_id == None:
        return {"name": "", "id": ""}
    account_id = str(account_id)

    no_name = {"name": "", "id": account_id}
    accounts_content = get_data(base_url + "/accounts", debug_output, headerMap, 3600)
    if accounts_content == None:
        return no_name

    accounts_output = json.decode(accounts_content, None)
    if type(accounts_output) != "dict":
        return no_name

    accounts = accounts_output.get("MediaContainer", {}).get("Account", [])
    if type(accounts) != "list":
        return no_name

    for account in accounts:
        if type(account) == "dict" and str(account.get("id", "")) == account_id:
            name = account.get("name", "")
            if type(name) == "string":
                return {"name": name.strip(), "id": account_id}

    return no_name

def find_valid_image(metadata, base_url, debug_output, headerMap, show_summary, ttl_seconds):
    img = None
    art_type = ""
    img_url = ""

    metadata_keys = metadata.keys()

    # thumb if art not available
    img = None
    valid_image = {
        "art": False,
        "parentArt": False,
        "grandparentArt": False,
        "thumb": False,
        "parentThumb": False,
        "grandparentThumb": False,
    }

    for key in metadata_keys:
        if key == "art" or key == "parentArt" or key == "grandparentArt" or (key == "thumb" and metadata["thumb"].endswith("/-1") == False) or key == "parentThumb" or key == "grandparentThumb":
            valid_image[key] = True

    # if show_summary is true, prioritize thumbs
    if show_summary:
        if metadata["type"] == "album" or metadata["type"] == "track" or metadata["type"] == "artist":
            if valid_image["thumb"] == True:
                art_type = "thumb"
                img_url = base_url + metadata[art_type]
                img = get_data(img_url, debug_output, headerMap, ttl_seconds)

            if valid_image["parentThumb"] == True and img == None:
                art_type = "parentThumb"
                img_url = base_url + metadata[art_type]
                img = get_data(img_url, debug_output, headerMap, ttl_seconds)
        else:
            if valid_image["parentThumb"] == True:
                art_type = "parentThumb"
                img_url = base_url + metadata[art_type]
                img = get_data(img_url, debug_output, headerMap, ttl_seconds)

            if valid_image["thumb"] == True and img == None:
                art_type = "thumb"
                img_url = base_url + metadata[art_type]
                img = get_data(img_url, debug_output, headerMap, ttl_seconds)

        if valid_image["grandparentThumb"] == True and img == None:
            art_type = "grandparentThumb"
            img_url = base_url + metadata[art_type]
            img = get_data(img_url, debug_output, headerMap, ttl_seconds)

        if valid_image["art"] == True and img == None:
            art_type = "art"
            img_url = base_url + metadata[art_type]
            img = get_data(img_url, debug_output, headerMap, ttl_seconds)

        if valid_image["parentArt"] == True and img == None:
            art_type = "parentArt"
            img_url = base_url + metadata[art_type]
            img = get_data(img_url, debug_output, headerMap, ttl_seconds)

        if valid_image["grandparentArt"] == True and img == None:
            art_type = "grandparentArt"
            img_url = base_url + metadata[art_type]
            img = get_data(img_url, debug_output, headerMap, ttl_seconds)
    else:
        if valid_image["art"] == True:
            art_type = "art"
            img_url = base_url + metadata[art_type]
            img = get_data(img_url, debug_output, headerMap, ttl_seconds)

        if valid_image["parentArt"] == True and img == None:
            art_type = "parentArt"
            img_url = base_url + metadata[art_type]
            img = get_data(img_url, debug_output, headerMap, ttl_seconds)

        if valid_image["grandparentArt"] == True and img == None:
            art_type = "grandparentArt"
            img_url = base_url + metadata[art_type]
            img = get_data(img_url, debug_output, headerMap, ttl_seconds)

        if valid_image["thumb"] == True and img == None:
            art_type = "thumb"
            img_url = base_url + metadata[art_type]
            img = get_data(img_url, debug_output, headerMap, ttl_seconds)

        if valid_image["parentThumb"] == True and img == None:
            art_type = "parentThumb"
            img_url = base_url + metadata[art_type]
            img = get_data(img_url, debug_output, headerMap, ttl_seconds)

        if valid_image["grandparentThumb"] == True and img == None:
            art_type = "grandparentThumb"
            img_url = base_url + metadata[art_type]
            img = get_data(img_url, debug_output, headerMap, ttl_seconds)

    validated_image = ""
    if img != None:
        validated_image = img

    return {"img": img, "art_type": art_type, "img_url": img_url, "validated_image": validated_image}

def display_message(debug_output, message_array = [], show_summary = False):
    if show_summary:
        img = PLEX_BANNER_PORTRAIT
    else:
        img = PLEX_BANNER

    if debug_output == False:
        return render.Root(
            render.Row(
                expanded = True,
                main_align = "space_evenly",
                cross_align = "center",
                children = [
                    render.Image(src = img, width = 64),
                ],
            ),
        )
    else:
        if len(message_array) == 0:
            message_array.append({"message": "Oops, something went wrong", "color": "#FF0000"})

        rendered_image = render.Image(
            width = 64,
            src = img,
        )
        return render_marquee(False, message_array, rendered_image, show_summary, debug_output)

def render_marquee(show_only_artwork, message_array, image, show_summary, debug_output, using_portrait_banner = False):
    icon_img = PLEX_ICON

    text_array = []
    index = 0
    max_length = 59
    string_length = 0
    full_message = ""
    for_break = False
    heading_lines = 0
    title_lines = 0
    user_lines = 0
    body_lines = 0
    for message in message_array:
        if show_summary == False:
            if index == len(message_array) - 1 or len(message["message"]) > 0:
                marquee_message = message["message"]
                local_length = len(marquee_message)
                if local_length > 0:
                    local_length = local_length + 1

                string_length = string_length + local_length

                if index == len(message_array) - 1 and string_length > max_length:
                    # marquee_message = marquee_message[0:local_length-(string_length-max_length+3)] + "..."
                    for_break = True
                elif index == len(message_array) - 1 and string_length <= max_length:
                    marquee_message = marquee_message[0:local_length]
                    for_break = True
                elif len(message["message"]) > 0:
                    # Heading
                    marquee_message = marquee_message + " "

                full_message = full_message + marquee_message
                text_array.append(render.Text(marquee_message, color = message["color"], font = "tom-thumb"))
                if for_break:
                    break
        elif len(message["message"]) > 0:
            output_text = wrap(message["message"], 9)

            if message["type"] == "heading":
                heading_lines = calculate_lines(output_text, 10)
                if debug_output:
                    print("heading_lines: " + str(heading_lines))
            elif message["type"] == "title":
                title_lines = calculate_lines(output_text, 10)
                if debug_output:
                    print("title_lines: " + str(title_lines))
            elif message["type"] == "user":
                user_lines = calculate_lines(output_text, 10)
                if debug_output:
                    print("user_lines: " + str(user_lines))
            elif message["type"] == "body":
                body_lines = calculate_lines(output_text, 10)
                if debug_output:
                    print("body_lines: " + str(body_lines))

            text_array.append(render.WrappedText(content = output_text, font = "tom-thumb", color = message["color"], width = 41))

        index = index + 1

    if show_summary == False and debug_output:
        print("Marquee text: " + full_message)

    if show_summary and show_only_artwork == False:
        total_lines = heading_lines + title_lines + user_lines + body_lines
        marquee_height = 32 + (total_lines - (total_lines * 0.62))

        children = [
            render.Column(
                expanded = True,
                main_align = "space_evenly",
                cross_align = "center",
                children = [image],
            ),
        ]

        if using_portrait_banner == False:
            children.append(render.Image(src = icon_img, width = 7, height = 7))

        return render.Root(
            delay = 90,
            show_full_animation = True,
            child = render.Box(
                render.Row(
                    children = [
                        render.Stack(
                            children = children,
                        ),
                        render.Padding(
                            pad = (1, 0, 0, 0),
                            child = render.Stack(
                                children = [
                                    render.Marquee(
                                        offset_start = 32,
                                        offset_end = 32,
                                        height = int(marquee_height),
                                        scroll_direction = "vertical",
                                        width = 41,
                                        child = render.Column(
                                            children = text_array,
                                        ),
                                    ),
                                    # render.Row(
                                    #     expanded=True,
                                    #     cross_align="end",
                                    #     main_align="end",
                                    #     children=[render.Image(src = icon_img, width = 7, height = 7)]
                                    # )
                                ],
                            ),
                        ),
                    ],
                ),
            ),
        )
    elif show_only_artwork == True:
        return render.Root(
            show_full_animation = True,
            child = render.Row(
                expanded = True,
                main_align = "space_evenly",
                cross_align = "center",
                children = [
                    image,
                ],
            ),
        )
    else:
        marquee_width = 57 + ((len(full_message)) - ((len(full_message)) * 0.9))

        return render.Root(
            show_full_animation = True,
            child = render.Column(
                children = [
                    render.Box(
                        width = 64,
                        height = 7,
                        child = render.Row(
                            expanded = True,
                            main_align = "space_evenly",
                            cross_align = "center",
                            children = [
                                render.Image(src = icon_img, width = 7, height = 7),
                                render.Padding(
                                    pad = (0, 1, 0, 0),
                                    child = render.Row(
                                        expanded = True,
                                        main_align = "space_evenly",
                                        cross_align = "center",
                                        children = [
                                            render.Marquee(
                                                scroll_direction = "horizontal",
                                                width = int(marquee_width),
                                                offset_start = 64,
                                                offset_end = 57,
                                                child = render.Row(text_array),
                                            ),
                                        ],
                                    ),
                                ),
                            ],
                        ),
                    ),
                    render.Padding(
                        pad = (0, 0, 0, 0),
                        child = render.Row(
                            expanded = True,
                            main_align = "space_evenly",
                            cross_align = "center",
                            children = [image],
                        ),
                    ),
                ],
            ),
        )

def calculate_lines(text, length):
    words = text.split(" ")
    currentlength = 0
    breaks = 0

    for word in words:
        subwords = text.split("\n")
        if len(subwords) > 0 or len(word) + currentlength >= length:
            # subwords = word
            # if len(subwords) + currentlength >= length:
            if len(subwords) == 0:
                breaks = breaks + 1
            else:
                breaks = len(subwords)
            currentlength = 0
        currentlength = currentlength + len(subwords) + 1

    return breaks + 1

def wrap(string, line_length):
    lines = string.split("\n")

    b = ""
    for line in lines:
        b = b + wrap_line(line, line_length)

    return b

def wrap_line(line, line_length):
    if len(line) == 0:
        return "\n"

    if len(line) <= line_length:
        return line + "\n"

    words = line.split(" ")
    cur_line_length = 0
    str_builder = ""

    index = 0
    for word in words:
        # If adding the new word to the current line would be too long,
        # then put it on a new line (and split it up if it's too long).
        if (index == 0 or (cur_line_length + len(word)) > line_length):
            # Only move down to a new line if we have text on the current line.
            # Avoids situation where
            # wrapped whitespace causes emptylines in text.
            if cur_line_length > 0:
                str_builder = str_builder + "\n"
                cur_line_length = 0

            # If the current word is too long
            # to fit on a line (even on its own),
            # then split the word up.
            for _ in range(5000):
                if len(word) <= line_length:
                    word = word + " "
                    break
                else:
                    str_builder = str_builder + word[0:line_length - 1]
                    if word.strip().rfind("-") == -1 and word.strip().rfind("'") == -1:
                        str_builder = str_builder + "-"
                    word = word[line_length - 1:len(word)]
                    str_builder = str_builder + "\n"

            # Remove leading whitespace from the word,
            # so the new line starts flush to the left.
            word = word.lstrip(" ")

        if word.rfind(" ") == -1:
            str_builder = str_builder + " " + word.strip()
        else:
            str_builder = str_builder + word.strip()

        cur_line_length = cur_line_length + len(word)

        index = index + 1

    return str_builder

def get_data(url, debug_output, headerMap = {}, ttl_seconds = 20):
    res = None
    if headerMap != {}:
        res = http.get(url, headers = headerMap, ttl_seconds = ttl_seconds)
    else:
        res = http.get(url, ttl_seconds = ttl_seconds)

    if res == None:
        return None

    if debug_output:
        print("status: " + str(res.status_code))
        print("Requested url: " + str(url))

    if res.status_code != 200:
        return None
    else:
        data = res.body()

        return data

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "plex_server_url",
                name = "Plex server URL (required)",
                desc = "Your Plex server URL.",
                icon = "globe",
                default = "",
            ),
            schema.Text(
                id = "plex_token",
                name = "Plex token (required)",
                desc = "Your Plex token.",
                icon = "key",
                default = "",
                secret = True,
            ),
            schema.Toggle(
                id = "show_heading",
                name = "Show heading",
                desc = "Display the media and library view type.",
                icon = "eye",
                default = True,
            ),
            schema.Toggle(
                id = "show_start_time",
                name = "Show start time",
                desc = "Show when playback started in the heading. Applies to playing and played.",
                icon = "clock",
                default = False,
            ),
            schema.Text(
                id = "heading_color",
                name = "Heading color",
                desc = "Heading color using Hex color codes. eg, `#FFA500`. This is the title in summary view, otherwise the media and library view type.",
                icon = "paintbrush",
                default = "#FFA500",
            ),
            schema.Text(
                id = "font_color",
                name = "Font color",
                desc = "Main font color using Hex color codes. eg, `#FFFFFF`. This is the summary in summary view, otherwise the title.",
                icon = "paintbrush",
                default = "#FFFFFF",
            ),
            schema.Toggle(
                id = "show_summary",
                name = "Show summary",
                desc = "Show summary if available.",
                icon = "alignLeft",
                default = False,
            ),
            schema.Toggle(
                id = "vertical_scroll",
                name = "Vertical scroll",
                desc = "Use the vertical scrolling layout, with artwork on the left, without the summary. 'Show summary' always uses this layout.",
                icon = "arrowsUpDown",
                default = False,
            ),
            schema.Toggle(
                id = "show_only_artwork",
                name = "Show Only Artwork",
                desc = "Display only the artwork. Overrides 'Show summary' and 'Show heading' configurations.",
                icon = "eye",
                default = False,
            ),
            schema.Toggle(
                id = "fit_screen",
                name = "Fit screen",
                desc = "Fit image on screen.",
                icon = "arrowsLeftRightToLine",
                default = True,
            ),
            schema.Toggle(
                id = "debug_output",
                name = "Toggle debug messages",
                desc = "Toggle debug messages. Will display the messages on the display if enabled.",
                icon = "bug",
                default = False,
            ),
            schema.Toggle(
                id = "show_library",
                name = "Show library",
                desc = "Show Plex library.",
                icon = "layerGroup",
                default = True,
            ),
            schema.Toggle(
                id = "show_recent",
                name = "Show played",
                desc = "Show last " + str(GET_TOP) + " recently played.",
                icon = "arrowTrendUp",
                default = True,
            ),
            schema.Toggle(
                id = "show_added",
                name = "Show added",
                desc = "Show last " + str(GET_TOP) + " recently added.",
                icon = "arrowTrendUp",
                default = True,
            ),
            schema.Toggle(
                id = "show_playing",
                name = "Show playing",
                desc = "Show now playing.",
                icon = "play",
                default = False,
            ),
            schema.Toggle(
                id = "show_username",
                name = "Show username",
                desc = "Show the Plex username of who is playing or played the media. Applies to playing and played.",
                icon = "user",
                default = False,
            ),
            schema.Toggle(
                id = "hide_when_idle",
                name = "Hide when nothing is playing",
                desc = "Applies when 'Show playing' is on. While nothing matching the filters is playing, the Playing view is left out; if it is the only view enabled, the app is skipped in the rotation.",
                icon = "eyeSlash",
                default = False,
            ),
            schema.Text(
                id = "username_color",
                name = "Username color",
                desc = "Username color using Hex color codes. eg, `#00BFFF`.",
                icon = "paintbrush",
                default = "#00BFFF",
            ),
            schema.Text(
                id = "tautulli_url",
                name = "Tautulli URL",
                desc = "Your Tautulli URL, eg `http://192.168.1.10:8181`. Optional; used for user aliases.",
                icon = "globe",
                default = "",
            ),
            schema.Text(
                id = "tautulli_api_key",
                name = "Tautulli API key",
                desc = "Your Tautulli API key, from Settings > Web Interface in Tautulli.",
                icon = "key",
                default = "",
                secret = True,
            ),
            schema.Toggle(
                id = "use_tautulli_alias",
                name = "Use Tautulli alias",
                desc = "With 'Show username' on, show the user's Tautulli friendly name instead of their Plex username. Needs the Tautulli URL and API key.",
                icon = "userTag",
                default = False,
            ),
            schema.Toggle(
                id = "hide_not_available",
                name = "Logo when nothing to show",
                desc = "When nothing matches the filters, for example when nothing is playing, show only the Plex logo instead of 'Not Available'.",
                icon = "eyeSlash",
                default = False,
            ),
            schema.Toggle(
                id = "filter_movie",
                name = "Filter by movies",
                desc = "Filter results by movies.",
                icon = "film",
                default = True,
            ),
            schema.Toggle(
                id = "filter_tv",
                name = "Filter by TV shows",
                desc = "Filter results by TV shows.",
                icon = "tv",
                default = True,
            ),
            schema.Toggle(
                id = "filter_music",
                name = "Filter by music",
                desc = "Filter results by music.",
                icon = "music",
                default = True,
            ),
        ],
    )
