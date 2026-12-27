from pathlib import Path
import hashlib
import xml.etree.ElementTree as ET
p=Path(__file__).resolve().parent.parent
proj=p/'Matchday.xcodeproj';proj.mkdir(exist_ok=True)
objects={}
def uid(s): return hashlib.sha1(s.encode()).hexdigest()[:24].upper()
def add(key,isa,**fields):
 i=uid(key);objects[i]={'isa':isa,**fields};return i
def ref(name,path,typ):return add(name,'PBXFileReference',path=path,lastKnownFileType=typ,sourceTree='<group>')
def product(name,path,typ):return add(name,'PBXFileReference',explicitFileType=typ,includeInIndex=0,path=path,sourceTree='BUILT_PRODUCTS_DIR')
def bf(name,r):return add(name,'PBXBuildFile',fileRef=r)
def phase(name,isa,files):return add(name,isa,buildActionMask=2147483647,files=files,runOnlyForDeploymentPostprocessing=0)
def cfg(name,settings):return add(name,'XCBuildConfiguration',buildSettings=settings,name=name.split(':')[-1])
def cfglist(name,common,debug,release):
 return add(name,'XCConfigurationList',buildConfigurations=[cfg(name+':Debug',{**common,**debug}),cfg(name+':Release',{**common,**release})],defaultConfigurationIsVisible=0,defaultConfigurationName='Release')
swiftfiles=sorted(x.name for x in (p/'App').glob('*.swift'))
appRefs=[ref('App:'+x,x,'sourcecode.swift') for x in swiftfiles]
resourceRefs=[ref('asset','Assets.xcassets','folder.assetcatalog'),ref('privacy','PrivacyInfo.xcprivacy','text.xml')]
misc=[ref('info','Info.plist','text.plist.xml'),ref('ent','FootballLeagues.entitlements','text.plist.entitlements')]
testRefs=[ref('test:'+x.name,x.name,'sourcecode.swift') for x in (p/'Tests').glob('*.swift')]
uiRefs=[ref('ui:'+x.name,x.name,'sourcecode.swift') for x in (p/'UITests').glob('*.swift')]
appProd=product('prodApp','FootballLeagues.app','wrapper.application')
testProd=product('prodTests','FootballLeaguesTests.xctest','wrapper.cfbundle')
uiProd=product('prodUITests','FootballLeaguesUITests.xctest','wrapper.cfbundle')
groups=[add('appGroup','PBXGroup',children=appRefs+resourceRefs+misc,path='App',sourceTree='<group>'),add('testsGroup','PBXGroup',children=testRefs,path='Tests',sourceTree='<group>'),add('uiGroup','PBXGroup',children=uiRefs,path='UITests',sourceTree='<group>')]
products=add('products','PBXGroup',children=[appProd,testProd,uiProd],name='Products',sourceTree='<group>')
root=add('root','PBXGroup',children=groups+[products],sourceTree='<group>')
common={'SDKROOT':'iphoneos','IPHONEOS_DEPLOYMENT_TARGET':'17.0','SWIFT_VERSION':'5.0','ENABLE_USER_SCRIPT_SANDBOXING':'YES','CLANG_ENABLE_MODULES':'YES','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator','TARGETED_DEVICE_FAMILY':'1,2'}
projectCfg=cfglist('projectCfg',common,{'SWIFT_ACTIVE_COMPILATION_CONDITIONS':'DEBUG','SWIFT_OPTIMIZATION_LEVEL':'-Onone','ENABLE_TESTABILITY':'YES'},{'SWIFT_COMPILATION_MODE':'wholemodule','SWIFT_OPTIMIZATION_LEVEL':'-O'})
appCfg=cfglist('appCfg',{'PRODUCT_NAME':'FootballLeagues','PRODUCT_BUNDLE_IDENTIFIER':'com.Taoufiq.Football-Leagues','INFOPLIST_FILE':'App/Info.plist','GENERATE_INFOPLIST_FILE':'NO','ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','MARKETING_VERSION':'1.0','CURRENT_PROJECT_VERSION':'1','CODE_SIGN_STYLE':'Automatic','MATCHDAY_PUSH_ENTITLEMENTS':'','CODE_SIGN_ENTITLEMENTS[sdk=iphoneos*]':'$(MATCHDAY_PUSH_ENTITLEMENTS)','FOOTBALL_API_BASE_URL':'https://football-leagues-gateway-toto1949.onrender.com','FOOTBALL_PRIVACY_URL':'https://github.com/toto1949/Football-Leagues/blob/matchday-sports-redesign/docs/PRIVACY.md','LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/Frameworks']},{'APS_ENVIRONMENT':'development'},{'APS_ENVIRONMENT':'production'})
testCfg=cfglist('testCfg',{'PRODUCT_BUNDLE_IDENTIFIER':'com.Taoufiq.Football-LeaguesTests','PRODUCT_NAME':'FootballLeaguesTests','GENERATE_INFOPLIST_FILE':'YES','BUNDLE_LOADER':'$(TEST_HOST)','TEST_HOST':'$(BUILT_PRODUCTS_DIR)/FootballLeagues.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/FootballLeagues','LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/Frameworks','@loader_path/Frameworks']},{},{})
uiCfg=cfglist('uiCfg',{'PRODUCT_BUNDLE_IDENTIFIER':'com.Taoufiq.Football-LeaguesUITests','PRODUCT_NAME':'FootballLeaguesUITests','GENERATE_INFOPLIST_FILE':'YES','TEST_TARGET_NAME':'FootballLeagues','LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/Frameworks','@loader_path/Frameworks']},{},{})
def phases(prefix,refs,resources=[]):
 return [phase(prefix+'Sources','PBXSourcesBuildPhase',[bf(prefix+'src'+r,r) for r in refs]),phase(prefix+'Frameworks','PBXFrameworksBuildPhase',[]),phase(prefix+'Resources','PBXResourcesBuildPhase',[bf(prefix+'res'+r,r) for r in resources])]
app=add('appTarget','PBXNativeTarget',name='FootballLeagues',productName='FootballLeagues',productReference=appProd,productType='com.apple.product-type.application',buildConfigurationList=appCfg,buildRules=[],buildPhases=phases('app',appRefs,resourceRefs),dependencies=[])
projectID=uid('project')
def dependency(name):
 proxy=add(name+'Proxy','PBXContainerItemProxy',containerPortal=projectID,proxyType=1,remoteGlobalIDString=app,remoteInfo='FootballLeagues')
 return add(name+'Dep','PBXTargetDependency',target=app,targetProxy=proxy)
test=add('testTarget','PBXNativeTarget',name='FootballLeaguesTests',productName='FootballLeaguesTests',productReference=testProd,productType='com.apple.product-type.bundle.unit-test',buildConfigurationList=testCfg,buildRules=[],buildPhases=phases('test',testRefs),dependencies=[dependency('test')])
ui=add('uiTarget','PBXNativeTarget',name='FootballLeaguesUITests',productName='FootballLeaguesUITests',productReference=uiProd,productType='com.apple.product-type.bundle.ui-testing',buildConfigurationList=uiCfg,buildRules=[],buildPhases=phases('ui',uiRefs),dependencies=[dependency('ui')])
project=add('project','PBXProject',attributes={'LastUpgradeCheck':'2600','BuildIndependentTargetsInParallel':'YES','TargetAttributes':{app:{'CreatedOnToolsVersion':'26.0'},test:{'CreatedOnToolsVersion':'26.0','TestTargetID':app},ui:{'CreatedOnToolsVersion':'26.0','TestTargetID':app}}},buildConfigurationList=projectCfg,compatibilityVersion='Xcode 14.0',developmentRegion='en',knownRegions=['en','Base'],hasScannedForEncodings=0,mainGroup=root,productRefGroup=products,projectDirPath='',projectRoot='',targets=[app,test,ui])
def q(s):return '"'+str(s).replace('\\','\\\\').replace('"','\\"').replace('\n','\\n')+'"'
def emit(v,level=0):
 space='\t'*level
 if isinstance(v,dict):return '{\n'+''.join(space+'\t'+q(k)+' = '+emit(x,level+1)+';\n' for k,x in v.items())+space+'}'
 if isinstance(v,list):return '(\n'+''.join(space+'\t'+emit(x,level+1)+',\n' for x in v)+space+')'
 return q(v)
(proj/'project.pbxproj').write_text('// !$*UTF8*$!\n'+emit({'archiveVersion':1,'classes':{},'objectVersion':56,'objects':objects,'rootObject':project})+'\n')
scheme=f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.7">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app}" BuildableName="FootballLeagues.app" BlueprintName="FootballLeagues" ReferencedContainer="container:Matchday.xcodeproj"/></BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{test}" BuildableName="FootballLeaguesTests.xctest" BlueprintName="FootballLeaguesTests" ReferencedContainer="container:Matchday.xcodeproj"/></TestableReference><TestableReference skipped="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ui}" BuildableName="FootballLeaguesUITests.xctest" BlueprintName="FootballLeaguesUITests" ReferencedContainer="container:Matchday.xcodeproj"/></TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app}" BuildableName="FootballLeagues.app" BlueprintName="FootballLeagues" ReferencedContainer="container:Matchday.xcodeproj"/></BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app}" BuildableName="FootballLeagues.app" BlueprintName="FootballLeagues" ReferencedContainer="container:Matchday.xcodeproj"/></BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/></Scheme>
'''
dest=proj/'xcshareddata/xcschemes';dest.mkdir(parents=True,exist_ok=True);(dest/'FootballLeagues.xcscheme').write_text(scheme);ET.fromstring(scheme)
print('Generated',len(objects),'objects,',len(swiftfiles),'app sources')
