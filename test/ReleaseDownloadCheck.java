import dev.orbit.atlas.ReleaseDownload;
import java.io.*;
import java.net.*;
import java.util.Arrays;

public final class ReleaseDownloadCheck {
    private static final String HASH="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
    interface Action { void run() throws Exception; }
    static void reject(Action a)throws Exception {
        try{a.run();}catch(IOException|SecurityException expected){return;}
        throw new AssertionError("Invalid input accepted");
    }
    static void check(byte[] bytes,long size,String hash,boolean cancel)throws Exception{
        ByteArrayOutputStream out=new ByteArrayOutputStream();
        ReleaseDownload.verify(new ByteArrayInputStream(bytes),out,size,hash,n->!cancel);
        if(!Arrays.equals(out.toByteArray(),bytes))throw new AssertionError();
    }
    public static void main(String[] args)throws Exception{
        byte[] abc={97,98,99};
        check(abc,3,HASH,false);
        reject(()->check(abc,2,HASH,false));
        reject(()->check(abc,5,HASH,false));
        reject(()->check(abc,3,HASH,true));
        reject(()->check(new byte[]{1,2,3},3,HASH,false));
        reject(()->check(abc,3,"",false));
        reject(()->ReleaseDownload.release("../5.0.0"));
        if(!ReleaseDownload.allowed(ReleaseDownload.release("5.0.0")))throw new AssertionError();
        for(String url:new String[]{"http://github.com/","https://github.com.test/","https://user@github.com/","https://github.com:1234/"})
            if(ReleaseDownload.allowed(new URL(url)))throw new AssertionError(url);
        if(args.length==2){
            File apk=new File(args[0]);
            try(InputStream input=new FileInputStream(apk)){
                ReleaseDownload.verify(input,null,apk.length(),args[1],n->true);
            }
        }
        System.out.println("Release transfer checks passed");
    }
}