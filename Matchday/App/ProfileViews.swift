import SwiftUI
import UIKit

struct ProfileHeader:View {
    let name:String
    let subtitle:String
    let icon:String
    var abbreviation:String?=nil
    var photo:LicensedProfilePhoto?=nil
    var photoLoading=false
    var official:OfficialMedia?=nil
    var portrait=false
    var body:some View{
        VStack(spacing:10){
            if let official,official.imageURL != nil{
                OfficialImage(media:official){placeholder}.frame(maxWidth:.infinity,maxHeight:portrait ? 200:130)
                    .accessibilityIdentifier("licensed-official-media")
                VStack(spacing:4){
                    Text(portrait ? "Licensed current-team portrait":"Licensed official image").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    if let source=official.creditURL{Link(official.credit,destination:source)}else{Text(official.credit)}
                }.font(.caption2).foregroundStyle(.secondary)
            }else if let photo,let url=photo.imageURL{
                AsyncImage(url:url){phase in
                    switch phase{
                    case .success(let picture):
                        picture.resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:235)
                            .accessibilityElement(children:.ignore).accessibilityHidden(false).accessibilityAddTraits(.isImage)
                            .accessibilityLabel("Editorial photo of "+name).accessibilityIdentifier("profile-editorial-photo")
                    case .empty:placeholder.overlay(alignment:.bottomTrailing){ProgressView().controlSize(.small)}
                    case .failure:placeholder
                    @unknown default:placeholder
                    }
                }.frame(maxWidth:.infinity)
                VStack(spacing:3){
                    if let source=photo.creditURL{Link("Photo: "+photo.author,destination:source).accessibilityIdentifier("profile-photo-credit")}
                    else{Text("Photo: "+photo.author)}
                    if let terms=photo.termsURL{Link(photo.license,destination:terms)}else{Text(photo.license)}
                    Text("Wikimedia Commons · "+photo.title).lineLimit(1)
                    if portrait{Text("Editorial portrait · may predate current team").font(.caption2)}
                }.font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }else{
                placeholder
                if photoLoading{ProgressView().controlSize(.small).accessibilityLabel("Loading verified photo")}
            }
            Text(name).font(.title2.bold()).multilineTextAlignment(.center)
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth:.infinity).padding(18).background(Theme.panel,in:RoundedRectangle(cornerRadius:18))
    }
    private var placeholder:some View{
        ZStack{
            RoundedRectangle(cornerRadius:20).fill(Theme.accent.opacity(0.12)).frame(width:80,height:80)
            if let abbreviation{Text(abbreviation).font(.title2.bold()).foregroundStyle(Theme.accent).lineLimit(1).minimumScaleFactor(0.5)}
            else{Image(systemName:icon).font(.system(size:34,weight:.medium)).foregroundStyle(Theme.accent)}
        }.accessibilityHidden(true)
    }
}
struct ProfileHonours:View{
    @ObservedObject var enrichment:ProfileEnrichmentStore
    let player:Bool
    var retry:()->Void
    @State private var expanded=false
    var body:some View{
        VStack(alignment:.leading,spacing:10){
            Label(player ? "Player achievements":"Honours & achievements",systemImage:"trophy.fill")
                .font(.headline).foregroundStyle(Theme.accent).accessibilityIdentifier("profile-achievements-heading")
            if enrichment.loading && enrichment.data==nil{
                ProgressView("Checking recorded honours…").frame(maxWidth:.infinity).padding(16)
            }else if let data=enrichment.data,!data.achievements.isEmpty{
                ForEach(Array(data.achievements.prefix(expanded ? data.achievements.count:5))){record in
                    if let url=record.link{
                        Link(destination:url){honourRow(record)}.buttonStyle(.plain)
                    }else{honourRow(record)}
                }
                if data.achievements.count>5{Button(expanded ? "Show fewer":"Show more recorded honours"){expanded.toggle()}.font(.subheadline.weight(.semibold))}
                Text(data.partial==true ? "Selected records; some sources are temporarily unavailable.":"Selected verified records, not a complete trophy count. Tap a record to view its source.").font(.caption).foregroundStyle(.secondary)
            }else{
                Text(enrichment.error != nil ? "Achievement records are temporarily unavailable." : "No verified achievement records are available for this profile yet.").font(.subheadline).foregroundStyle(.secondary)
                if enrichment.error != nil{Button("Retry achievements",action:retry).font(.caption.weight(.semibold))}
            }
        }.padding(14).frame(maxWidth:.infinity,alignment:.leading).background(Theme.panel,in:RoundedRectangle(cornerRadius:14))
    }
    private func honourRow(_ record:ProfileAchievement)->some View{
        HStack(alignment:.top,spacing:12){
            Image(systemName:player ? "medal.fill":"trophy.fill").foregroundStyle(.orange).font(.title3).frame(width:30,height:30)
            VStack(alignment:.leading,spacing:4){Text(record.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                if let period=record.period{Text(period).font(.caption).foregroundStyle(.secondary)}
                Text(record.source).font(.caption2).foregroundStyle(.secondary)}
            Spacer();Image(systemName:"arrow.up.right").font(.caption2).foregroundStyle(.secondary)
        }.padding(.vertical,8).accessibilityElement(children:.combine)
    }
}
struct ProfileFact:View {
    let title:String
    let value:String
    var body:some View{
        HStack{Text(title).foregroundStyle(.secondary);Spacer();Text(value).fontWeight(.semibold).multilineTextAlignment(.trailing)}
            .font(.subheadline).padding(12).background(Theme.panel,in:RoundedRectangle(cornerRadius:10))
    }
}
struct StandingRowView:View{
    let row:Standing
    var body:some View{
        HStack(spacing:8){
            Text(String(row.position)).frame(width:29)
            ClubBadge(team:row.team,compact:true)
            Text(row.team.name).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength:3)
            Text(String(row.played)).frame(width:35)
            Text(String(row.goalDifference)).frame(width:35)
            Text(String(row.points)).fontWeight(.bold).foregroundStyle(Theme.accent).frame(width:42)
        }.font(.subheadline.monospacedDigit()).padding(.vertical,13).padding(.horizontal,8)
            .background(Theme.panel,in:RoundedRectangle(cornerRadius:12)).accessibilityElement(children:.combine)
    }
}
struct FootballCompetitionProfileView:View {
    @EnvironmentObject private var store:MatchdayStore
    @StateObject private var enrichment=ProfileEnrichmentStore()
    let competition:FootballCompetition
    private var enrichmentQuery:ProfileEnrichmentQuery{.competition(.football,code:competition.code)}
    @State private var table:StandingsEnvelope?
    @State private var loading=false
    @State private var error:String?
    private var matches:[FootballMatch]{store.displayedMatches.filter{$0.competition.code==competition.code}}
    private var teams:[FootballTeam] {
        var seen=Set<Int>()
        return ((table?.standings.map(\.team) ?? [])+matches.flatMap{[$0.home,$0.away]}).filter{$0.id>0 && seen.insert($0.id).inserted}.sorted{$0.name<$1.name}
    }
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:12){
            ProfileHeader(name:competition.name,subtitle:competition.region+" · Football",icon:"trophy.fill",photo:enrichment.data?.image,photoLoading:enrichment.loading,official:table?.competitionMedia ?? competition.officialMedia)
            Button{store.togglePin(competition)}label:{Label(store.isPinned(competition) ? "Competition pinned":"Pin competition",systemImage:store.isPinned(competition) ? "pin.fill":"pin").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent)
            Text("Standings").font(.headline)
            tableSection
            Text("Matches on "+store.date.formatted(date:.abbreviated,time:.omitted)).font(.headline)
            if matches.isEmpty{Text("No matches on the selected date.").foregroundStyle(.secondary)}
            ForEach(matches){match in NavigationLink{MatchDetail(match:match)}label:{MatchCard(match:match)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
            Text("Teams").font(.headline)
            if teams.isEmpty{Text("No teams available from this competition yet.").foregroundStyle(.secondary)}
            ForEach(teams){team in
                NavigationLink{FootballTeamProfileView(team:team,competition:competition,standing:table?.standings.first(where:{$0.team.id==team.id}))}label:{
                    HStack{ClubBadge(team:team,compact:true);Text(team.name);Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)}.padding(12).background(Theme.panel,in:RoundedRectangle(cornerRadius:10))
                }.buttonStyle(.plain)
            }
            Text("Football data: Football-Data.org").font(.caption2).foregroundStyle(.secondary)
        }.padding()}.background(Theme.dark.ignoresSafeArea())
            .navigationTitle("Competition profile").navigationBarTitleDisplayMode(.inline).task(id:competition.code){await load()}.task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}.refreshable{await load();await enrichment.load(enrichmentQuery,force:true)}
    }
    @ViewBuilder private var tableSection:some View {
        if loading{ProgressView("Loading standings…").frame(maxWidth:.infinity).padding()}
        if let error{Text(error).foregroundStyle(.secondary).font(.footnote)}
        if let rows=table?.standings,!rows.isEmpty{
            if table?.stale==true{Text("Cached standings").font(.caption).foregroundStyle(.secondary)}
            HStack{Text("#").frame(width:29);Text("Club");Spacer();Text("P").frame(width:35);Text("GD").frame(width:35);Text("PTS").frame(width:42)}.font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(rows){row in
                NavigationLink{FootballTeamProfileView(team:row.team,competition:competition,standing:row)}label:{StandingRowView(row:row)}.buttonStyle(.plain)
            }
        }else if !loading && error==nil{Text("No league table available for this competition.").foregroundStyle(.secondary)}
    }
    private func load() async {
        guard competition.hasLeagueTable, store.dataMode != "demo" else{return}
        loading=true;error=nil;defer{loading=false}
        do{let result=try await FootballAPI().standings(competition.code);if !Task.isCancelled{table=result}}
        catch{if !Task.isCancelled{self.error=error.localizedDescription}}
    }
}
struct FootballTeamProfileView:View {
    @EnvironmentObject private var store:MatchdayStore
    @StateObject private var enrichment=ProfileEnrichmentStore()
    let team:FootballTeam
    private var enrichmentQuery:ProfileEnrichmentQuery{.club(team.name)}
    let competition:FootballCompetition?
    var standing:Standing?=nil
    @State private var profile:ClubProfileEnvelope?
    @State private var loading=false
    @State private var error:String?
    private var games:[FootballMatch]{store.displayedMatches.filter{$0.involves([team.id])}}
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:12){
            ProfileHeader(name:profile?.name ?? team.name,subtitle:profile?.region ?? competition?.name ?? "Football",icon:"sportscourt",abbreviation:team.initials,photo:enrichment.data?.image,photoLoading:enrichment.loading,official:profile?.team.officialMedia ?? team.officialMedia)
            Button{store.toggle(team)}label:{Label(store.favoriteIDs.contains(team.id) ? "Following team":"Follow team",systemImage:store.favoriteIDs.contains(team.id) ? "star.fill":"star").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).accessibilityIdentifier("club-profile-follow")
            if loading{ProgressView("Loading team profile…").frame(maxWidth:.infinity)}
            if let error{Text(error).font(.footnote).foregroundStyle(.secondary);Button("Retry team details"){Task{await load()}}}
            if let p=profile{
                if p.stale{Text("Cached club information").font(.caption).foregroundStyle(.secondary)}
                if let region=p.region{ProfileFact(title:"Country",value:region)}
                if let venue=p.venue{ProfileFact(title:"Stadium",value:venue)}
                if let founded=p.founded{ProfileFact(title:"Founded",value:String(founded))}
            }
            if let standing{
                Text("Current league table").font(.headline)
                ProfileFact(title:"Position",value:String(standing.position))
                ProfileFact(title:"Played",value:String(standing.played))
                ProfileFact(title:"Won / Drawn / Lost",value:"\\(standing.won) / \\(standing.draw) / \\(standing.lost)")
                ProfileFact(title:"Points",value:String(standing.points))
            }
            ProfileHonours(enrichment:enrichment,player:false,retry:{Task{await enrichment.load(enrichmentQuery,force:true)}})
            Text("Competitions").font(.headline)
            let competitions=profile?.competitions.isEmpty==false ? (profile?.competitions ?? []):competition.map{[$0]} ?? []
            if competitions.isEmpty{Text("Competition details not available.").foregroundStyle(.secondary)}
            ForEach(competitions){c in
                NavigationLink{FootballCompetitionProfileView(competition:c)}label:{HStack{Label(c.name,systemImage:"trophy");Spacer();Image(systemName:"chevron.right").font(.caption)}.padding(12).background(Theme.panel,in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain)
            }
            Text("Selected day's matches").font(.headline)
            if games.isEmpty{Text("No matches on the currently selected date.").foregroundStyle(.secondary)}
            ForEach(games){match in NavigationLink{MatchDetail(match:match)}label:{MatchCard(match:match)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
            if let squad=profile?.squad,!squad.isEmpty{
                Text("Squad").font(.headline)
                ForEach(squad){player in NavigationLink{SquadPlayerProfileView(player:player,team:team.name)}label:{HStack{VStack(alignment:.leading){Text(player.name).fontWeight(.medium);if let position=player.position{Text(position).font(.caption).foregroundStyle(.secondary)}};Spacer();Image(systemName:"chevron.right").font(.caption)}.padding(12).background(Theme.panel,in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain)}
            }else if !loading{Text("Squad details are available when supplied by the data provider. Open a match to see confirmed lineups.").font(.caption).foregroundStyle(.secondary)}
            Text("Club data: Football-Data.org").font(.caption2).foregroundStyle(.secondary)
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Team profile").navigationBarTitleDisplayMode(.inline).task(id:team.id){await load()}.task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}.refreshable{await load();await enrichment.load(enrichmentQuery,force:true)}
    }
    private func load() async {
        guard store.dataMode != "demo" else{return}
        loading=true;error=nil;defer{loading=false}
        do{let result=try await FootballAPI().teamProfile(team.id);if !Task.isCancelled{profile=result}}
        catch{if !Task.isCancelled{self.error=error.localizedDescription}}
    }
}
struct SquadPlayerProfileView:View {
    @StateObject private var enrichment=ProfileEnrichmentStore()
    let player:SquadPlayer;let team:String
    private var enrichmentQuery:ProfileEnrichmentQuery{.player(player.name,team:team)}
    var body:some View{
        ScrollView{VStack(alignment:.leading,spacing:12){
            ProfileHeader(name:player.name,subtitle:team,icon:"person.crop.circle",photo:enrichment.data?.image,photoLoading:enrichment.loading,official:player.officialMedia,portrait:true)
            if let position=player.position{ProfileFact(title:"Position",value:position)}
            if let nationality=player.nationality{ProfileFact(title:"Nationality",value:nationality)}
            ProfileHonours(enrichment:enrichment,player:true,retry:{Task{await enrichment.load(enrichmentQuery,force:true)}})
            Text("Squad information from Football-Data.org. Open an individual match for available match statistics.").font(.caption).foregroundStyle(.secondary)
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Player profile").navigationBarTitleDisplayMode(.inline).task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}
    }
}
struct PlayerMatchProfileView:View {
    @StateObject private var enrichment=ProfileEnrichmentStore()
    let player:PitchPlayer;let team:String
    private var enrichmentQuery:ProfileEnrichmentQuery{.player(player.name,team:team)}
    var body:some View{
        ScrollView{VStack(alignment:.leading,spacing:12){
            ProfileHeader(name:player.name,subtitle:team+" · Football",icon:"person.crop.circle",abbreviation:player.number,photo:enrichment.data?.image,photoLoading:enrichment.loading,official:player.officialMedia,portrait:true)
            if let number=player.number{ProfileFact(title:"Shirt number",value:number)}
            if player.captain{ProfileFact(title:"Role",value:"Captain")}
            if let status=player.status{ProfileFact(title:"Match status",value:status.replacingOccurrences(of:"_",with:" ").capitalized)}
            Text("Match statistics").font(.headline)
            if player.stats.isEmpty{EmptyPanel(icon:"chart.bar",title:"Not available yet",detail:"Player statistics are shown when published by PitchAPI.")}
            ForEach(player.stats){stat in ProfileFact(title:stat.title,value:stat.value)}
            Text("PitchAPI · stats for this match, not season totals.").font(.caption).foregroundStyle(.secondary)
            ProfileHonours(enrichment:enrichment,player:true,retry:{Task{await enrichment.load(enrichmentQuery,force:true)}})
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Player profile").navigationBarTitleDisplayMode(.inline).task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}
    }
}
struct SportCompetitionProfileView:View {
    @StateObject private var enrichment=ProfileEnrichmentStore()
    @EnvironmentObject private var multi:MultiSportsStore
    @EnvironmentObject private var store:MatchdayStore
    let sport:SportKind
    var root=false
    private var enrichmentQuery:ProfileEnrichmentQuery{.competition(sport)}
    @State private var query=""
    @State private var includeArchive=false
    private var directory:SportTeamDirectory?{multi.directories[sport]}
    private var hasArchive:Bool{sport == .basketball && directory?.teams.contains(where:{$0.conference==nil||$0.division==nil})==true}
    private var displayedTeams:[SportTeamProfile]{
        let all=directory?.teams ?? []
        if sport == .basketball && !includeArchive{return all.filter{$0.conference != nil && $0.division != nil}}
        return all
    }
    private var teams:[SportTeamProfile] {
        displayedTeams.filter{query.isEmpty||$0.name.localizedCaseInsensitiveContains(query)}.sorted{$0.name<$1.name}
    }
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:12){
            ProfileHeader(name:sport.leagueTitle,subtitle:sport.title+" · United States",icon:sport.icon,photo:enrichment.data?.image,photoLoading:enrichment.loading,official:directory?.competitionMedia)
            Button{multi.togglePin(sport)}label:{Label(multi.pinnedSports.contains(sport) ? "Competition pinned":"Pin competition",systemImage:multi.pinnedSports.contains(sport) ? "pin.fill":"pin").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent)
            if root{EmptyPanel(icon:"list.number",title:"Standings unavailable",detail:"The current BALLDONTLIE free plan provides games and team directories, not official "+sport.leagueTitle+" standings.")}
            HStack{Text(sport.leagueTitle+" teams").font(.headline);Spacer();if directory != nil{Text(String(displayedTeams.count)).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)}}
            if multi.directoryLoading.contains(sport)&&directory==nil{ProgressView("Loading teams…").frame(maxWidth:.infinity).padding()}
            if let error=multi.directoryErrors[sport]{Text(error).font(.footnote).foregroundStyle(.secondary);Button("Retry team directory"){Task{await multi.loadDirectory(sport,force:true)}}}
            if let directory, directory.stale{Text("Cached team directory").font(.caption).foregroundStyle(.secondary)}
            if hasArchive{
                Toggle("Include historical franchises",isOn:$includeArchive).font(.caption).tint(Theme.accent)
                if !includeArchive{Text("Showing teams with a current conference and division.").font(.caption2).foregroundStyle(.secondary)}
            }
            if directory != nil{TextField("Search "+sport.leagueTitle+" teams",text:$query).textFieldStyle(.roundedBorder)}
            ForEach(teams){team in
                NavigationLink{SportTeamProfileView(team:team.participant,sport:sport)}label:{
                    HStack(spacing:12){SportBadge(team:team.participant)
                        VStack(alignment:.leading,spacing:3){Text(team.name).font(.subheadline.weight(.semibold));Text([team.conference,team.division].compactMap{$0}.joined(separator:" · ")).font(.caption2).foregroundStyle(.secondary)}
                        Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.padding(10).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                }.buttonStyle(.plain).accessibilityIdentifier("directory-team-"+team.id)
            }
            if multi.selected==sport{
                Text("Selected day's games").font(.headline)
                if multi.games.isEmpty{Text("No games on the selected date.").foregroundStyle(.secondary)}
                ForEach(multi.games){game in NavigationLink{SportGameDetail(game:game)}label:{SportGameRow(game:game)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
            }
            Text("Sports data: BALLDONTLIE. Team directory is not a league ranking.").font(.caption2).foregroundStyle(.secondary)
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle(root ? sport.leagueTitle+" Tables":"Competition profile")
            .navigationBarTitleDisplayMode(.inline).task(id:sport){await multi.loadDirectory(sport)}.task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}.refreshable{await multi.loadDirectory(sport,force:true);await enrichment.load(enrichmentQuery,force:true)}
    }
}
struct SportTeamProfileView:View{
    @StateObject private var enrichment=ProfileEnrichmentStore()
    @EnvironmentObject private var multi:MultiSportsStore
    let team:SportParticipant
    let sport:SportKind
    private var enrichmentQuery:ProfileEnrichmentQuery{.club(team.name,sport:sport)}
    private var metadata:SportTeamProfile?{multi.directories[sport]?.teams.first(where:{$0.id==team.id})}
    private var games:[SportGame]{multi.games.filter{$0.sport==sport&&($0.home.id==team.id||$0.away.id==team.id)}}
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:12){
            ProfileHeader(name:team.name,subtitle:sport.leagueTitle+" · "+sport.title,icon:sport.icon,abbreviation:team.initials,photo:enrichment.data?.image,photoLoading:enrichment.loading,official:metadata?.officialMedia ?? team.officialMedia)
            Button{multi.toggleFollow(team)}label:{Label(multi.isFollowing(team) ? "Following team":"Follow team",systemImage:multi.isFollowing(team) ? "star.fill":"star").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).accessibilityIdentifier("sports-profile-follow")
            if let metadata{
                if let region=metadata.region{ProfileFact(title:"Location",value:region)}
                if let conference=metadata.conference{ProfileFact(title:"Conference / league",value:conference)}
                if let division=metadata.division{ProfileFact(title:"Division",value:division)}
            }else if multi.directoryLoading.contains(sport){ProgressView("Loading team details…").frame(maxWidth:.infinity)}
            else if let error=multi.directoryErrors[sport]{Text(error).font(.caption).foregroundStyle(.secondary);Button("Retry team details"){Task{await multi.loadDirectory(sport,force:true)}}}
            ProfileHonours(enrichment:enrichment,player:false,retry:{Task{await enrichment.load(enrichmentQuery,force:true)}})
            NavigationLink{SportCompetitionProfileView(sport:sport)}label:{HStack{Label(sport.leagueTitle,systemImage:"trophy");Spacer();Image(systemName:"chevron.right")}.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)
            Text("Selected day's games").font(.headline)
            if games.isEmpty{Text("No games on the selected date.").foregroundStyle(.secondary)}
            ForEach(games){game in NavigationLink{SportGameDetail(game:game)}label:{SportGameRow(game:game)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
            Text("Team data: BALLDONTLIE. League standings and extended player stats are not on the current free plan.").font(.caption2).foregroundStyle(.secondary)
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Team profile").navigationBarTitleDisplayMode(.inline)
            .task(id:sport){await multi.loadDirectory(sport)}.task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}
    }
}
