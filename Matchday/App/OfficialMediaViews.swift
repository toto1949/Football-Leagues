import SwiftUI
import UIKit

// MARK: - Explicitly licensed raster assets
private final class SameHostImageRedirect: NSObject,URLSessionTaskDelegate {
    let host:String
    init(host:String){self.host=host}
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void){
        guard request.url?.scheme=="https",request.url?.host==host,request.url?.user==nil,request.url?.password==nil else{completionHandler(nil);return}
        completionHandler(request)
    }
}
struct OfficialImage<Placeholder:View>:View {
    let media:OfficialMedia?
    @ViewBuilder var placeholder:()->Placeholder
    @State private var raster:UIImage?
    var body:some View{
        Group{
            if let raster,media?.imageURL != nil{Image(uiImage:raster).resizable().scaledToFit()}
            else{placeholder()}
        }.task(id:media?.imageURL?.absoluteString){
            raster=nil
            guard let url=media?.imageURL,let host=url.host else{return}
            let config=URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest=20;config.timeoutIntervalForResource=25
            let session=URLSession(configuration:config,delegate:SameHostImageRedirect(host:host),delegateQueue:nil)
            defer{session.finishTasksAndInvalidate()}
            do{
                let (data,response)=try await session.data(from:url)
                guard !Task.isCancelled,let http=response as? HTTPURLResponse,(200..<300).contains(http.statusCode),http.url?.host==host,http.url?.scheme=="https",
                      let mime=http.mimeType,["image/png","image/jpeg","image/webp"].contains(mime),data.count<=3*1024*1024 else{return}
                raster=UIImage(data:data)
            }catch{/* Existing neutral graphic remains, no unapproved image fallback. */}
        }
    }
}
