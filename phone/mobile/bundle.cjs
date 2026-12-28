const {W,U,M,O}=process.env
const esbuild=require(W+'/deps/node_modules/esbuild')
esbuild.build({entryPoints:[O+'/mobile/bridge.ts'],bundle:true,platform:'browser',target:'es2021',minify:true,alias:{'expo-crypto':O+'/mobile/random.ts','@react-native-async-storage/async-storage':O+'/mobile/storage.ts',orca:U,'mobile-manifest':M+'/manifest.json'},nodePaths:[W+'/deps/node_modules'],outfile:W+'/bridge.js'}).catch(()=>process.exitCode=1)
