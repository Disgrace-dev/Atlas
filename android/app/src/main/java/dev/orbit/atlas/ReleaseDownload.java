package dev.orbit.atlas;

import java.io.*;
import java.net.*;
import java.security.*;
import java.util.Locale;

/** Streaming transfer into the private update cache. No tokens or user data are attached. */
public final class ReleaseDownload {
    public static final long LIMIT = 512L * 1024 * 1024;
    public interface Progress { boolean accept(long bytes); }

    public static URL release(String version) throws IOException {
        if (!version.matches("[0-9]{1,5}\\.[0-9]{1,5}\\.[0-9]{1,5}")) throw new IOException("version");
        return new URL("https://github.com/Disgrace-dev/Atlas/releases/download/v"+version+"/Atlas-"+version+".apk");
    }

    public static boolean allowed(URL url) {
        String host=url.getHost().toLowerCase(Locale.ROOT);
        return "https".equals(url.getProtocol()) && url.getUserInfo()==null &&
            (url.getPort()==-1 || url.getPort()==443) &&
            (host.equals("github.com") || host.equals("release-assets.githubusercontent.com") ||
             host.equals("objects.githubusercontent.com") || host.equals("github-releases.githubusercontent.com"));
    }

    public static void verify(InputStream in,OutputStream out,long size,String hash,Progress progress) throws IOException,GeneralSecurityException {
        if (size<=0 || size>LIMIT || !hash.matches("[a-f0-9]{64}")) throw new SecurityException("metadata");
        MessageDigest sha=MessageDigest.getInstance("SHA-256");
        byte[] buffer=new byte[65536];
        long count=0;
        for(int n;(n=in.read(buffer))!=-1;){
            count+=n;
            if(count>size)throw new SecurityException("size");
            if(!progress.accept(count))throw new InterruptedIOException("cancel");
            sha.update(buffer,0,n);
            if(out!=null)out.write(buffer,0,n);
        }
        if(count!=size)throw new EOFException("partial");
        StringBuilder actual=new StringBuilder();
        for(byte b:sha.digest())actual.append(String.format(Locale.ROOT,"%02x",b&255));
        if(!hash.equals(actual.toString()))throw new SecurityException("digest");
    }

    public static void fetch(String version,File file,long size,String hash,Progress progress) throws IOException,GeneralSecurityException {
        URL url=release(version);
        long offset=file.length();
        if(offset>=size)offset=0;
        for(int redirects=0;redirects<5;redirects++){
            if(!allowed(url))throw new SecurityException("url");
            HttpURLConnection c=(HttpURLConnection)url.openConnection();
            try{
                c.setConnectTimeout(12000);
                c.setReadTimeout(20000);
                c.setInstanceFollowRedirects(false);
                c.setUseCaches(false);
                c.setRequestProperty("Accept-Encoding","identity");
                c.setRequestProperty("User-Agent","Atlas-Android-Updater");
                if(offset>0)c.setRequestProperty("Range","bytes="+offset+"-");
                int status=c.getResponseCode();
                if(status==301||status==302||status==303||status==307||status==308){
                    String location=c.getHeaderField("Location");
                    if(location==null)throw new IOException("missing redirect");
                    url=new URL(url,location);
                    continue;
                }
                if(status==200)offset=0;
                else if(status!=206||offset==0||!("bytes "+offset+"-"+(size-1)+"/"+size).equals(c.getHeaderField("Content-Range")))throw new IOException("http "+status);
                long length=c.getContentLengthLong();
                if(length>=0&&length!=size-offset)throw new SecurityException("size");
                try(InputStream input=c.getInputStream();FileOutputStream output=new FileOutputStream(file,offset>0)){
                    byte[] data=new byte[65536];
                    for(int n;(n=input.read(data))!=-1;){
                        offset+=n;
                        if(offset>size)throw new SecurityException("size");
                        if(!progress.accept(offset))throw new InterruptedIOException("cancel");
                        output.write(data,0,n);
                    }
                    output.getFD().sync();
                }
                try(InputStream full=new FileInputStream(file)){
                    final long downloaded=offset;
                    verify(full,null,size,hash,n->progress.accept(downloaded));
                }
                return;
            }finally{c.disconnect();}
        }
        throw new IOException("redirects");
    }
}
